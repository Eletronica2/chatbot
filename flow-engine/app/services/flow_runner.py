"""Core conversational flow runner"""
from __future__ import annotations

import re
import unicodedata
from typing import Any, Dict, List, Optional, Set

from app.domain.flow import FlowDefinition, FlowExecutionRequest, FlowExecutionResponse, FlowState
from app.services.business_hours import apply_contextual_cta, open_status
from app.services.question_router import is_specific_question


class FlowRunner:
    """Evaluates flow transitions and produces structured responses"""

    # Maximum number of silent-state hops to prevent infinite loops
    _MAX_SILENT_HOPS = 5

    async def run(
        self,
        definition: FlowDefinition,
        request: FlowExecutionRequest,
    ) -> FlowExecutionResponse:
        session_state = dict(request.session_state or {})
        enabled = set(request.enabled_modules or [])
        current_state_name = (
            session_state.get("current_state")
            or session_state.get("last_state")
            or definition.start_state
        )
        # A session parked in a state of a disabled module (e.g. a legacy order step) restarts from the flow start.
        restarted = not self._allowed(definition.get_state(current_state_name), enabled)
        if restarted:
            current_state_name = definition.start_state
            session_state["current_state"] = session_state["last_state"] = current_state_name
        # Only data an enabled state collects survives; anything from a disabled module or an older flow version
        # never flows back out (to the AI, to the next turns).
        live_keys = {s.collect for s in definition.states.values() if s.collect and self._allowed(s, enabled)}
        kept = {} if restarted else {k: v for k, v in dict(session_state.get("collected_data") or {}).items()
                                     if k in live_keys}
        session_state["collected_data"] = kept
        text_candidates = self._extract_text_candidates(request.message)
        detected_intent = self._extract_detected_intent(request.message)

        # Collect user input into collected_data if the current state has a 'collect' field
        current_state_for_collect = definition.get_state(current_state_name)
        collected_data: Dict[str, Any] = dict(session_state.get("collected_data") or {})
        if (
            current_state_for_collect
            and current_state_for_collect.collect
            and text_candidates
        ):
            field_key = current_state_for_collect.collect
            collected_data[field_key] = text_candidates[0]
            session_state["collected_data"] = collected_data

        # Opt-in per flow: a specific question goes to the AI instead of a keyword screen (generic menu). Handoff
        # transitions stay deterministic; collect states (orders in progress) are never bypassed.
        if self._prefers_ai(definition, current_state_for_collect, text_candidates):
            handoff_state = self._matching_handoff_transition(
                definition, current_state_for_collect, text_candidates, session_state, enabled
            )
            if handoff_state:
                return self._build_response(
                    definition,
                    handoff_state,
                    session_state,
                    enabled,
                    detected_intent=detected_intent,
                    resolution_reason="transition_match",
                    collected_data=collected_data,
                )
            return self._ai_fallback_response(definition, current_state_for_collect, session_state, detected_intent,
                                              collected_data, enabled, reason="specific_question")

        intent_state = self._find_state_by_intent(
            definition=definition,
            detected_intent=detected_intent,
            text_candidates=text_candidates,
            enabled=enabled,
        )

        has_previous_state = bool(
            session_state.get("current_state") or session_state.get("last_state")
        )
        if intent_state and (
            not has_previous_state or intent_state.state != current_state_name
        ):
            return self._build_response(
                definition,
                intent_state,
                session_state,
                enabled,
                detected_intent=detected_intent,
                resolution_reason="intent_match",
                collected_data=collected_data,
            )

        current_state = definition.get_state(current_state_name)
        if not current_state:
            return FlowExecutionResponse(
                handled=False,
                detected_intent=detected_intent,
                session_state=session_state,
                metadata={
                    "flow": definition.name,
                    "state": current_state_name,
                    "error": "state_not_found",
                },
            )

        # 1. Try local state transitions first
        next_state = self._resolve_transition(
            current_state,
            definition,
            request,
            text_candidates=text_candidates,
            enabled=enabled,
        )
        if next_state:
            return self._build_response(
                definition,
                next_state,
                session_state,
                enabled,
                detected_intent=detected_intent,
                resolution_reason="transition_match",
                collected_data=collected_data,
            )

        # 2. Try global transitions
        global_next = self._check_global_transitions(
            definition,
            text_candidates,
            session_state,
            enabled,
        )
        if global_next:
            # Smart reentry: save current state so the flow can resume
            smart_reentry = has_previous_state and bool(session_state.get("current_state"))
            if smart_reentry:
                session_state["_reentry_state"] = current_state_name
                session_state["_reentry_flow"] = definition.name
            resp = self._build_response(
                definition,
                global_next,
                session_state,
                enabled,
                detected_intent=detected_intent,
                resolution_reason="global_transition",
                collected_data=collected_data,
            )
            resp.smart_reentry = smart_reentry
            return resp

        # 3. Handle first-message start if no transition matched
        if not has_previous_state:
            return self._build_response(
                definition,
                current_state,
                session_state,
                enabled,
                detected_intent=detected_intent,
                resolution_reason="flow_start",
                collected_data=collected_data,
            )

        # 3. Check if current state or flow has fallback_ai enabled
        if current_state.fallback_ai or definition.fallback_ai:
            return self._ai_fallback_response(definition, current_state, session_state, detected_intent,
                                              collected_data, enabled)

        return FlowExecutionResponse(
            handled=False,
            detected_intent=detected_intent,
            session_state=session_state,
            metadata={
                "flow": definition.name,
                "state": current_state.state,
                "error": "no_transition_match",
            },
            collected_data=collected_data,
        )

    def _build_response(
        self,
        definition: FlowDefinition,
        state: FlowState,
        session_state: Dict[str, Any],
        enabled: Set[str],
        *,
        detected_intent: str | None = None,
        resolution_reason: str | None = None,
        collected_data: Optional[Dict[str, Any]] = None,
        _silent_hops: int = 0,
    ) -> FlowExecutionResponse:
        session_state = dict(session_state)
        session_state["last_state"] = state.state
        session_state["current_state"] = state.state
        session_state["last_flow"] = definition.name
        session_state["active_flow"] = definition.name
        if collected_data:
            session_state["collected_data"] = collected_data

        # Auto-avalia condições contextuais (ex.: horário de atendimento SIM/NÃO).
        if _silent_hops < self._MAX_SILENT_HOPS:
            contextual = self._resolve_contextual_transition(
                state, definition, session_state, enabled
            )
            if contextual is not None:
                return self._build_response(
                    definition,
                    contextual,
                    session_state,
                    enabled,
                    detected_intent=detected_intent,
                    resolution_reason=resolution_reason or "business_hours_condition",
                    collected_data=collected_data,
                    _silent_hops=_silent_hops + 1,
                )

        # Handle silent states: change state, follow default transition, no message
        if state.silent and _silent_hops < self._MAX_SILENT_HOPS:
            next_state = self._resolve_default_transition(state, definition)
            if next_state and self._allowed(next_state, enabled):
                return self._build_response(
                    definition,
                    next_state,
                    session_state,
                    enabled,
                    detected_intent=detected_intent,
                    resolution_reason=resolution_reason,
                    collected_data=collected_data,
                    _silent_hops=_silent_hops + 1,
                )
            # Silent with no transition — just update state silently
            return FlowExecutionResponse(
                handled=False,
                detected_intent=detected_intent,
                session_state=session_state,
                metadata={
                    "flow": definition.name,
                    "state": state.state,
                    "resolution_reason": "silent_state_no_transition",
                },
                collected_data=collected_data or {},
            )

        options = self._visible_options(definition, state, enabled)
        personalized = self._render_message(
            definition, state, enabled, session_state=session_state
        )
        metadata: Dict[str, Any] = {
            "flow": definition.name,
            "state": state.state,
            "options": options,
            "hook": state.hook,
            "flow_state_message": personalized,
        }
        if detected_intent:
            metadata["detected_intent"] = detected_intent
        if resolution_reason:
            metadata["resolution_reason"] = resolution_reason
        if definition.fallback_ai or state.fallback_ai:
            metadata["fallback_ai_available"] = True
        if collected_data:
            metadata["collected_data"] = collected_data

        return FlowExecutionResponse(
            handled=bool(personalized.strip() or options),
            reply_text=personalized or None,
            detected_intent=detected_intent,
            session_state=session_state,
            metadata=metadata,
            requires_handoff=state.requires_handoff,
            collected_data=collected_data or {},
            # Successful transitions must not trigger Gemini; unmatched
            # fallback_ai is handled separately with reply_text=None.
            requires_ai_fallback=False,
        )

    def _resolve_default_transition(
        self, state: FlowState, definition: FlowDefinition
    ) -> Optional[FlowState]:
        """Find the first 'always'/'default' transition for a silent state."""
        for transition in state.transitions:
            cond = (transition.condition or "").strip().lower()
            if cond in {"*", "always", "default", "any"}:
                return definition.get_state(transition.target_state)
        # If no default, use the first transition
        if state.transitions:
            return definition.get_state(state.transitions[0].target_state)
        return None

    def _resolve_transition(
        self,
        state: FlowState,
        definition: FlowDefinition,
        request: FlowExecutionRequest,
        *,
        text_candidates: Optional[List[str]] = None,
        enabled: Optional[Set[str]] = None,
    ) -> Optional[FlowState]:
        if not state.transitions:
            return None

        if text_candidates is None:
            text_candidates = self._extract_text_candidates(request.message)
        hours = (definition.metadata or {}).get("business_hours")
        for transition in state.transitions:
            if self._condition_matches(
                transition.condition,
                text_candidates,
                request.session_state,
                business_hours=hours,
            ):
                next_state = definition.get_state(transition.target_state)
                if next_state and self._allowed(next_state, enabled or set()):
                    return next_state
        return None

    @staticmethod
    def _allowed(state: Optional[FlowState], enabled: Set[str]) -> bool:
        return state is None or not state.requires_module or state.requires_module in enabled

    def _visible_options(self, definition: FlowDefinition, state: FlowState, enabled: Set[str]) -> List[Dict[str, Any]]:
        """Hide options that lead into a state of a disabled module (e.g. "Fazer pedido" without Pedidos)."""
        visible = []
        for option in state.options:
            required = (option.metadata or {}).get("requires_module")
            if required and required not in enabled:
                continue
            value = [self._normalize_text(option.value)]
            target = next((definition.get_state(t.target_state) for t in state.transitions
                           if self._condition_matches(t.condition, value, {})), None)
            if target is not None and not self._allowed(target, enabled):
                continue
            visible.append(option.model_dump())
        return visible

    def _render_message(
        self,
        definition: FlowDefinition,
        state: FlowState,
        enabled: Set[str],
        *,
        session_state: Optional[Dict[str, Any]] = None,
    ) -> str:
        message = state.message or ""
        for module, replacements in (state.lines_without_module or {}).items():
            if module in enabled:
                continue
            lines = []
            for line in message.splitlines():
                key = next((k for k in replacements if k and k in line), None)
                if key is None:
                    lines.append(line)
                elif replacements[key]:
                    lines.append(replacements[key])
            message = re.sub(r"\n{3,}", "\n\n", "\n".join(lines)) + ("\n" if message.endswith("\n") else "")
        business_hours = (definition.metadata or {}).get("business_hours")
        simulated_now = None
        raw_sim = (session_state or {}).get("simulated_at")
        if isinstance(raw_sim, str) and raw_sim.strip():
            try:
                from datetime import datetime as _dt
                simulated_now = _dt.fromisoformat(raw_sim.strip().replace("Z", "+00:00"))
            except ValueError:
                simulated_now = None
        return apply_contextual_cta(
            message,
            business_hours,
            ordering="orders" in enabled,
            now=simulated_now,
        )

    def _prefers_ai(
        self,
        definition: FlowDefinition,
        state: Optional[FlowState],
        text_candidates: List[str],
    ) -> bool:
        if not definition.prefer_ai_for_specific_questions or state is None or state.collect:
            return False
        if not (state.fallback_ai or definition.fallback_ai) or not text_candidates:
            return False
        return is_specific_question(text_candidates[0], definition.specific_question_generic_terms)

    def _matching_handoff_transition(
        self,
        definition: FlowDefinition,
        state: FlowState,
        text_candidates: List[str],
        session_state: Dict[str, Any],
        enabled: Set[str],
    ) -> Optional[FlowState]:
        for condition, target in [*((t.condition, t.target_state) for t in state.transitions),
                                  *((g.condition, g.target_state) for g in definition.global_transitions)]:
            target_state = definition.get_state(target)
            if target_state and target_state.requires_handoff and self._allowed(target_state, enabled) and self._condition_matches(
                condition, text_candidates, session_state
            ):
                return target_state
        return None

    def _ai_fallback_response(
        self,
        definition: FlowDefinition,
        state: FlowState,
        session_state: Dict[str, Any],
        detected_intent: Optional[str],
        collected_data: Dict[str, Any],
        enabled: Set[str],
        *,
        reason: str = "fallback_ai",
    ) -> FlowExecutionResponse:
        flow_msg = self._render_message(
            definition, state, enabled, session_state=session_state
        )
        return FlowExecutionResponse(
            handled=True,
            reply_text=None,  # AI will fill this
            detected_intent=detected_intent,
            session_state=session_state,
            metadata={
                "flow": definition.name,
                "state": state.state,
                "resolution_reason": "fallback_ai",
                "routing": reason,
                "options": self._visible_options(definition, state, enabled),
                "flow_state_message": flow_msg,
            },
            collected_data=collected_data,
            requires_ai_fallback=True,
        )

    def _check_global_transitions(
        self,
        definition: FlowDefinition,
        text_candidates: List[str],
        session_state: Dict[str, Any],
        enabled: Optional[Set[str]] = None,
    ) -> Optional[FlowState]:
        """Check global transitions — evaluated when no local transition matches."""
        for gt in definition.global_transitions:
            if self._condition_matches(gt.condition, text_candidates, session_state):
                target = definition.get_state(gt.target_state)
                if target and self._allowed(target, enabled or set()):
                    return target
        return None

    def _extract_text_candidates(self, message: Dict[str, Any]) -> List[str]:
        candidates: List[str] = []
        if not isinstance(message, dict):
            return candidates

        for key in ("content", "text", "body", "value", "message"):
            value = message.get(key)
            if value:
                candidates.append(self._normalize_text(str(value)))

        raw = message.get("raw_content")
        if isinstance(raw, dict):
            for key in ("id", "value", "payload", "title"):
                value = raw.get(key)
                if value:
                    candidates.append(self._normalize_text(str(value)))

        metadata = message.get("metadata")
        if isinstance(metadata, dict):
            for key in ("selected_option", "option_id", "choice"):
                value = metadata.get(key)
                if value:
                    candidates.append(self._normalize_text(str(value)))

        # Remove blanks and duplicates preserving order
        seen = set()
        unique_candidates = []
        for candidate in candidates:
            if candidate and candidate not in seen:
                seen.add(candidate)
                unique_candidates.append(candidate)
        return unique_candidates

    def _normalize_text(self, text: str) -> str:
        """Lowercase, strip accents, and trim whitespace for robust matching."""
        stripped = (text or "").strip().lower()
        normalized = unicodedata.normalize("NFKD", stripped)
        return "".join(ch for ch in normalized if not unicodedata.combining(ch))

    def _contains_phrase(self, haystack: str, needle: str) -> bool:
        """Match a phrase as whole words, not as a substring inside another word."""
        if not haystack or not needle:
            return False
        if haystack == needle:
            return True
        # Whole words, tolerant to the plural of the last word ("tradicional" ~ "tradicionais", "doce" ~ "doces").
        head, _, last = needle.rpartition(" ")
        forms = {last, last + "s", last + "es"}
        if last.endswith("l"):
            forms.add(last[:-1] + "is")
        if last.endswith("m"):
            forms.add(last[:-1] + "ns")
        prefix = re.escape(head + " ") if head else ""
        alternatives = "|".join(re.escape(form) for form in sorted(forms, key=len, reverse=True))
        pattern = r"(^|[^a-z0-9])" + prefix + "(?:" + alternatives + r")([^a-z0-9]|$)"
        return re.search(pattern, haystack) is not None

    def _extract_detected_intent(self, message: Dict[str, Any]) -> Optional[str]:
        if not isinstance(message, dict):
            return None

        metadata = message.get("metadata")
        if isinstance(metadata, dict):
            for key in ("detected_intent", "intent"):
                value = metadata.get(key)
                if isinstance(value, str) and value.strip():
                    return value.strip().lower()
        for key in ("detected_intent", "intent"):
            value = message.get(key)
            if isinstance(value, str) and value.strip():
                return value.strip().lower()
        return None

    def _find_state_by_intent(
        self,
        *,
        definition: FlowDefinition,
        detected_intent: Optional[str],
        text_candidates: List[str],
        enabled: Optional[Set[str]] = None,
    ) -> Optional[FlowState]:
        if not detected_intent and not text_candidates:
            return None

        normalized_intent = (detected_intent or "").strip().lower()

        # Classifier intents map by exact/canonical key, not loose substring.
        resolved_intent = self._canonicalize_detected_intent(
            normalized_intent, definition.intent_aliases
        )
        # User text still uses phrase aliases ("status do pedido" → consultar)
        resolved_from_text = None
        for candidate in text_candidates:
            resolved_from_text = self._resolve_alias(candidate, definition.intent_aliases)
            if resolved_from_text:
                break

        effective_intents = {normalized_intent}
        if resolved_intent:
            effective_intents.add(resolved_intent)
        if resolved_from_text:
            effective_intents.add(resolved_from_text)

        for state in definition.states.values():
            if not state.intent_triggers or not self._allowed(state, enabled or set()):
                continue
            for trigger in state.intent_triggers:
                normalized_trigger = (trigger or "").strip().lower()
                if not normalized_trigger:
                    continue
                # Check exact match or substring against all effective intents
                for eff_intent in effective_intents:
                    if eff_intent and (
                        eff_intent == normalized_trigger
                        or normalized_trigger in eff_intent
                        or eff_intent in normalized_trigger
                    ):
                        return state
                # Check if any text candidate contains the trigger as a phrase
                if any(self._contains_phrase(candidate, normalized_trigger) for candidate in text_candidates):
                    return state
        return None

    def _canonicalize_detected_intent(
        self,
        detected_intent: str,
        intent_aliases: Dict[str, List[str]],
    ) -> Optional[str]:
        """Map IntentService names onto YAML canonical intents without substring false positives."""
        if not detected_intent:
            return None
        normalized = detected_intent.strip().lower()
        if intent_aliases and normalized in intent_aliases:
            return normalized
        if intent_aliases:
            for intent_name in intent_aliases:
                key = (intent_name or "").strip().lower()
                if key and (normalized == key or normalized.startswith(f"{key}_")):
                    return key
        return None

    def _resolve_alias(
        self, text: str, intent_aliases: Dict[str, List[str]]
    ) -> Optional[str]:
        """Return canonical intent name if user text contains an alias phrase."""
        if not text or not intent_aliases:
            return None
        normalized = self._normalize_text(text)
        if not normalized:
            return None
        for intent_name, aliases in intent_aliases.items():
            key = self._normalize_text(intent_name)
            if key and self._contains_phrase(normalized, key):
                return intent_name
            for alias in aliases:
                alias_norm = self._normalize_text(alias)
                if alias_norm and self._contains_phrase(normalized, alias_norm):
                    return intent_name
        return None

    def _simulated_now(self, session_state: Dict[str, Any] | None):
        raw_sim = (session_state or {}).get("simulated_at")
        if isinstance(raw_sim, str) and raw_sim.strip():
            try:
                from datetime import datetime as _dt
                return _dt.fromisoformat(raw_sim.strip().replace("Z", "+00:00"))
            except ValueError:
                return None
        return None

    def _resolve_contextual_transition(
        self,
        state: FlowState,
        definition: FlowDefinition,
        session_state: Dict[str, Any],
        enabled: Set[str],
    ) -> Optional[FlowState]:
        """Resolve business_hours:open/closed without waiting for user text."""
        if not state.transitions:
            return None
        has_bh = any(
            (t.condition or "").strip().lower().startswith("business_hours:")
            for t in state.transitions
        )
        if not has_bh:
            return None
        for transition in state.transitions:
            if self._condition_matches(
                transition.condition,
                [],
                session_state,
                business_hours=(definition.metadata or {}).get("business_hours"),
            ):
                next_state = definition.get_state(transition.target_state)
                if next_state and self._allowed(next_state, enabled):
                    return next_state
        return None

    def _condition_matches(
        self,
        condition: str,
        text_candidates: List[str],
        session_state: Dict[str, Any],
        *,
        business_hours: Dict[str, Any] | None = None,
    ) -> bool:
        if not condition:
            return False

        normalized = condition.strip()
        lowered = normalized.lower()

        if lowered in {"*", "always", "default", "any"}:
            return True

        if lowered.startswith("business_hours:"):
            expected = lowered.split(":", 1)[1].strip()
            hours = business_hours
            if hours is None and isinstance(session_state, dict):
                hours = session_state.get("_business_hours")  # optional override
            is_open, _ = open_status(hours, now=self._simulated_now(session_state))
            if expected in {"open", "aberto", "sim", "true"}:
                return is_open
            if expected in {"closed", "close", "fechado", "nao", "não", "false"}:
                return not is_open
            return False

        if lowered.startswith("contains:"):
            term = self._normalize_text(lowered.split(":", 1)[1].strip())
            return any(self._contains_phrase(candidate, term) for candidate in text_candidates)

        if lowered.startswith("equals:"):
            term = self._normalize_text(lowered.split(":", 1)[1].strip())
            return any(candidate == term for candidate in text_candidates)

        if lowered.startswith("regex:"):
            pattern = lowered.split(":", 1)[1].strip()
            try:
                regex = re.compile(pattern, re.IGNORECASE)
            except re.error:
                return False
            return any(regex.search(candidate or "") for candidate in text_candidates)

        if lowered.startswith("state:"):
            expected_state = lowered.split(":", 1)[1].strip()
            last_state = str((session_state or {}).get("last_state", "")).lower()
            return last_state == expected_state

        # Plain string equality fallback (also normalized)
        term = self._normalize_text(lowered)
        return any(candidate == term for candidate in text_candidates)
