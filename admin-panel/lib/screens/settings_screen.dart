import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:yaml/yaml.dart';

import '../services/actions_service.dart';
import '../services/auth_service.dart';
import '../services/flow_admin_service.dart';
import '../services/tenant_service.dart';
import '../theme/app_motion.dart';
import '../theme/app_tokens.dart';
import '../widgets/premium_ui.dart';

// Tokens V3 (aliases locais para o editor de automações).
const _kBg = AppColors.background;
const _kSurface = AppColors.surface;
const _kCard = AppColors.surfaceElevated;
const _kInput = AppColors.backgroundElevated;
const _kSubCard = AppColors.workspace;
const _kBorder = AppColors.border;
const _kText = AppColors.text;
const _kMuted = AppColors.textSecondary;
const _kSubtle = AppColors.textTertiary;
const _kAccent = AppColors.primary;
const _kAccentSoft = AppColors.primaryHover;
const _kOnAccent = AppColors.onPrimary;
const _kSuccess = AppColors.success;
const _kDanger = AppColors.danger;
const double _kSplit = 1100;

/// Converte um identificador tecnico (snake_case ou kebab-case) em um nome
/// amigavel em Title Case. Quando uma `description`/`displayName` for fornecida
/// e nao estiver vazia, ela e preferida.
String humanizeFlowName(String? technicalName, {String? displayName}) {
  final display = (displayName ?? '').trim();
  if (display.isNotEmpty) {
    return display;
  }
  final raw = (technicalName ?? '').trim();
  if (raw.isEmpty) return 'Automa\u00e7\u00e3o';
  final tokens = raw
      .replaceAll(RegExp(r'[_\-]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .split(' ');
  final lowered = {
    'da', 'de', 'do', 'das', 'dos', 'e', 'para', 'pra', 'em', 'com', 'a', 'o',
    'as', 'os', 'no', 'na', 'nos', 'nas',
  };
  final buffer = <String>[];
  for (var i = 0; i < tokens.length; i++) {
    final token = tokens[i].trim();
    if (token.isEmpty) continue;
    final lower = token.toLowerCase();
    if (i > 0 && lowered.contains(lower)) {
      buffer.add(lower);
    } else {
      buffer.add(lower[0].toUpperCase() + lower.substring(1));
    }
  }
  return buffer.join(' ');
}

class _OptionDraft {
  final TextEditingController labelCtrl;
  final TextEditingController valueCtrl;
  String targetState;

  _OptionDraft({String label = '', String value = '', this.targetState = ''})
      : labelCtrl = TextEditingController(text: label),
        valueCtrl = TextEditingController(text: value);

  void dispose() {
    labelCtrl.dispose();
    valueCtrl.dispose();
  }
}

class _TransitionDraft {
  final TextEditingController keywordCtrl;
  String targetState;

  _TransitionDraft({String keyword = '', this.targetState = ''})
      : keywordCtrl = TextEditingController(text: keyword);

  void dispose() => keywordCtrl.dispose();
}

/// Chave virtual usada quando a etapa deve encaminhar para um atendente humano.
/// Selecionada por padrao no dropdown de Acoes.
const String _kHandoffActionKey = 'handoff';

/// Item de menu para o dropdown de Acoes do editor.
class _ActionOption {
  const _ActionOption({
    required this.key,
    required this.label,
    required this.type,
    required this.icon,
  });

  final String key;
  final String label;
  final String type;
  final IconData icon;
}

/// Chaves de etapa mantidas ao salvar pelo editor visual (o módulo Pedidos depende delas).
const List<String> _kPreservedStateKeys = <String>['requires_module', 'lines_without_module'];

enum _NodeKind { message, condition }

class _StateDraft {
  final TextEditingController nameCtrl;
  final TextEditingController msgCtrl;
  final TextEditingController hookActionCtrl;
  final List<_OptionDraft> options;
  final List<_TransitionDraft> transitions;
  bool requiresHandoff;
  bool humanTone;
  bool expanded;
  Offset position;
  /// Bloco de condição com caminhos independentes SIM / NÃO.
  _NodeKind kind;

  /// Chaves que o editor não exibe mas precisa regravar (ex.: `requires_module` do módulo Pedidos).
  final Map<String, dynamic> preserved;

  /// Chave da acao selecionada no dropdown de Acoes.
  /// - `_kHandoffActionKey` => encaminha para atendente (default)
  /// - Qualquer outro valor => corresponde a uma `flow_actions` cadastrada.
  String selectedActionKey;

  _StateDraft({
    String name = '',
    String message = '',
    String hookAction = '',
    List<_OptionDraft>? options,
    List<_TransitionDraft>? transitions,
    this.requiresHandoff = false,
    this.humanTone = false,
    this.expanded = false,
    this.position = Offset.zero,
    this.kind = _NodeKind.message,
    String? selectedActionKey,
    Map<String, dynamic>? preserved,
  })  : preserved = preserved ?? <String, dynamic>{},
        nameCtrl = TextEditingController(text: name),
        msgCtrl = TextEditingController(text: message),
        hookActionCtrl = TextEditingController(text: hookAction),
        options = options ?? <_OptionDraft>[],
        transitions = transitions ?? <_TransitionDraft>[],
        selectedActionKey = selectedActionKey ??
            (hookAction.trim().isNotEmpty
                ? hookAction.trim()
                : (requiresHandoff ? _kHandoffActionKey : _kHandoffActionKey));

  String get name => nameCtrl.text.trim();

  String get message => msgCtrl.text.trim();

  bool get isCondition => kind == _NodeKind.condition;

  String get yesTarget {
    for (final t in transitions) {
      final k = t.keywordCtrl.text.trim().toLowerCase();
      if (k == 'sim' || k == 'yes' || k == 'true') return t.targetState;
    }
    return transitions.isNotEmpty ? transitions.first.targetState : '';
  }

  String get noTarget {
    for (final t in transitions) {
      final k = t.keywordCtrl.text.trim().toLowerCase();
      if (k == 'nao' || k == 'não' || k == 'no' || k == 'false') {
        return t.targetState;
      }
    }
    return transitions.length > 1 ? transitions[1].targetState : '';
  }

  void setYesNoTargets({required String yes, required String no}) {
    for (final t in transitions) {
      t.dispose();
    }
    transitions
      ..clear()
      ..add(_TransitionDraft(keyword: 'sim', targetState: yes))
      ..add(_TransitionDraft(keyword: 'nao', targetState: no));
  }

  void dispose() {
    nameCtrl.dispose();
    msgCtrl.dispose();
    hookActionCtrl.dispose();
    for (final option in options) {
      option.dispose();
    }
    for (final transition in transitions) {
      transition.dispose();
    }
  }
}

class _FlowDraft {
  final TextEditingController nameCtrl;
  final TextEditingController descCtrl;
  String startState;
  final Map<String, dynamic> preservedYamlBlocks;
  final List<_StateDraft> states;

  _FlowDraft({
    required String name,
    String description = '',
    this.startState = '',
    Map<String, dynamic>? preservedYamlBlocks,
    List<_StateDraft>? states,
  })  : nameCtrl = TextEditingController(text: name),
        descCtrl = TextEditingController(text: description),
        preservedYamlBlocks = preservedYamlBlocks ?? <String, dynamic>{},
        states = states ?? <_StateDraft>[];

  String get name => nameCtrl.text.trim();

  String get description => descCtrl.text.trim();

  List<String> get stateNames =>
      states.map((state) => state.name).where((name) => name.isNotEmpty).toList();

  void dispose() {
    nameCtrl.dispose();
    descCtrl.dispose();
    for (final state in states) {
      state.dispose();
    }
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const String _fallbackTenantId = String.fromEnvironment(
    'TENANT_ID',
    defaultValue: 'default',
  );

  String get _tenantId => authService.tenantId ?? _fallbackTenantId;

  bool get _isSystemAdminHomeContext =>
      authService.isSuperadmin && _tenantId == (authService.homeTenantId ?? '');

  final TextEditingController _simulationInputCtrl = TextEditingController();
  final ScrollController _simulationScrollCtrl = ScrollController();
  final TextEditingController _flowSearchCtrl = TextEditingController();

  List<FlowSummaryModel> _flows = <FlowSummaryModel>[];
  bool _loadingFlows = true;
  String? _flowsError;
  bool _loadingDraft = false;
  String? _draftError;
  bool _compactEditorOpen = false;
  String? _selectedFlowName;
  _FlowDraft? _draft;
  bool _saving = false;
  bool _restoring = false;
  String? _saveFeedback;
  FlowYamlDetail? _draftDetail;
  bool _aiEnabled = false;
  String _automationFilter = 'all';
  bool _sendingSimulation = false;
  int _rightPanelTab = 0;
  String? _previewCurrentStep;
  List<Map<String, String>> _previewHistory = <Map<String, String>>[];
  String _simulationPhoneNumber = 'sim-init';

  @override
  void initState() {
    super.initState();
    _simulationPhoneNumber = 'sim-${DateTime.now().millisecondsSinceEpoch}';
    _init();
  }

  @override
  void dispose() {
    _simulationInputCtrl.dispose();
    _simulationScrollCtrl.dispose();
    _flowSearchCtrl.dispose();
    _draft?.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    if (_isSystemAdminHomeContext) {
      if (!mounted) {
        return;
      }
      setState(() {
        _flows = <FlowSummaryModel>[];
        _loadingFlows = false;
        _draft?.dispose();
        _draft = null;
      });
      return;
    }

    try {
      final settings = await tenantService.fetchTenantSettings(_tenantId);
      if (mounted) {
        setState(() => _aiEnabled = settings.aiEnabled);
      }
    } catch (_) {}

    await _reloadFlows();
  }

  Future<void> _reloadFlows() async {
    if (_isSystemAdminHomeContext) {
      if (!mounted) {
        return;
      }
      setState(() {
        _flows = <FlowSummaryModel>[];
        _loadingFlows = false;
      });
      return;
    }

    setState(() {
      _loadingFlows = true;
      _flowsError = null;
    });
    try {
      final flows = await flowAdminService.listFlows();
      if (mounted) {
        setState(() {
          _flows = flows;
          _loadingFlows = false;
          _flowsError = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingFlows = false;
          _flowsError = 'Não foi possível carregar as automações.';
        });
      }
    }
  }

  Future<void> _selectFlow(String name, {bool openCompact = true}) async {
    setState(() {
      _selectedFlowName = name;
      _loadingDraft = true;
      _draftError = null;
      _draft?.dispose();
      _draft = null;
      _draftDetail = null;
      _saveFeedback = null;
      if (openCompact) _compactEditorOpen = true;
    });

    try {
      final detail = await flowAdminService.getFlowDetail(name);
      final draft = _parseYaml(name, detail.yamlContent);
      if (!mounted) {
        return;
      }
      setState(() {
        _draft = draft;
        _draftDetail = detail;
        _loadingDraft = false;
        _draftError = null;
      });
      _resetPreview(draft);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loadingDraft = false;
        _draftError = 'Não foi possível carregar esta automação.';
      });
      _showErr('Erro ao carregar automa\u00e7\u00e3o: $error');
    }
  }

  _FlowDraft _parseYaml(String fallback, String src) {
    try {
      final doc = loadYaml(src);
      if (doc is! Map) {
        return _FlowDraft(name: fallback);
      }

      final data = doc;
      final name = data['name']?.toString() ?? fallback;
      final description = data['description']?.toString() ?? '';
      final rootFallbackAi = data['fallback_ai'] == true;
      final preserved = <String, dynamic>{};
      for (final key in <String>[
        'business_hours',
        'intent_aliases',
        'global_transitions',
        'knowledge',
      ]) {
        if (data.containsKey(key)) {
          preserved[key] = _yamlToPlain(data[key]);
        }
      }
      final rawStartState =
          (data['start_state'] ?? data['start'])?.toString() ?? '';
      final statesMap = data['states'];
      final states = <_StateDraft>[];
      final idToDisplay = <String, String>{};

      if (statesMap is Map) {
        for (final entry in statesMap.entries) {
          final stateId = entry.key.toString();
          final stateData = entry.value is Map
              ? entry.value as Map
              : <dynamic, dynamic>{};
          final displayName = stateData['display_name']?.toString().trim();
          final userFacingName =
              displayName != null && displayName.isNotEmpty
                  ? displayName
                  : _humanizeStateId(stateId);
          final message = stateData['message']?.toString() ?? '';
          final requiresHandoff = stateData['requires_handoff'] == true;
          final stateFallbackAi = stateData['fallback_ai'] == true;
          final isGreetingState = stateId.contains('boas') ||
              stateId.contains('greeting') ||
              stateId.contains('saudacao');
          final humanTone = stateFallbackAi ||
              (rootFallbackAi && isGreetingState && stateData['fallback_ai'] != false);
          final hookData = stateData['hook'];
          final hookAction = hookData is Map
              ? (hookData['action'] ?? hookData['name'])?.toString() ?? ''
              : '';

          final options = <_OptionDraft>[];
          final rawOptions = stateData['options'];
          if (rawOptions is List) {
            for (final rawOption in rawOptions) {
              if (rawOption is! Map) {
                continue;
              }
              final label = (rawOption['label'] ?? rawOption['text'])?.toString() ?? '';
              final value = (rawOption['value'] ?? rawOption['id'] ?? label)
                      ?.toString() ??
                  '';
              options.add(_OptionDraft(label: label, value: value));
            }
          }

          final transitions = <_TransitionDraft>[];
          final rawTransitions = stateData['transitions'];
          if (rawTransitions is List) {
            for (final rawTransition in rawTransitions) {
              if (rawTransition is! Map) {
                continue;
              }
              final condition = rawTransition['condition']?.toString() ?? '';
              final target = (rawTransition['target_state'] ??
                          rawTransition['target'] ??
                          rawTransition['next_state'] ??
                          rawTransition['next'])
                      ?.toString() ??
                  '';
              final keyword = () {
                final c = condition.trim();
                final lower = c.toLowerCase();
                if (lower.startsWith('contains:')) {
                  return c.substring(9).trim();
                }
                if (lower.startsWith('business_hours:')) {
                  final mode = lower.substring('business_hours:'.length).trim();
                  return (mode == 'open' || mode == 'aberto') ? 'sim' : 'nao';
                }
                return c;
              }();
              final normalizedKeyword = keyword.toLowerCase();
              var consumedByOption = false;

              for (final option in options) {
                final optionValue = option.valueCtrl.text.trim().toLowerCase();
                final optionLabel = option.labelCtrl.text.trim().toLowerCase();
                if (normalizedKeyword.isNotEmpty &&
                    (normalizedKeyword == optionValue ||
                        normalizedKeyword == optionLabel)) {
                  option.targetState = target;
                  consumedByOption = true;
                  break;
                }
              }

              if (!consumedByOption) {
                transitions.add(
                  _TransitionDraft(keyword: keyword, targetState: target),
                );
              }
            }
          }

          final rawKind = (stateData['kind'] ?? stateData['type'] ?? stateData['node_kind'])
              ?.toString()
              .trim()
              .toLowerCase();
          var kind = _NodeKind.message;
          if (rawKind == 'condition' || rawKind == 'condicao' || rawKind == 'condição') {
            kind = _NodeKind.condition;
          } else if (transitions.length >= 2) {
            final keys = transitions
                .map((t) => t.keywordCtrl.text.trim().toLowerCase())
                .toSet();
            if (keys.contains('sim') &&
                (keys.contains('nao') || keys.contains('não') || keys.contains('no'))) {
              kind = _NodeKind.condition;
            }
            final rawConds = (rawTransitions is List)
                ? rawTransitions
                    .whereType<Map>()
                    .map((t) => (t['condition']?.toString() ?? '').toLowerCase())
                    .toList()
                : const <String>[];
            if (rawConds.any((c) => c.startsWith('business_hours:'))) {
              kind = _NodeKind.condition;
            }
          }

          states.add(
            _StateDraft(
              name: userFacingName,
              message: message,
              hookAction: hookAction,
              options: options,
              transitions: transitions,
              requiresHandoff: requiresHandoff,
              humanTone: humanTone,
              kind: kind,
              preserved: <String, dynamic>{
                for (final key in _kPreservedStateKeys)
                  if (stateData.containsKey(key)) key: _yamlToPlain(stateData[key]),
              },
            ),
          );
          idToDisplay[stateId] = userFacingName;
        }

        for (final state in states) {
          for (final option in state.options) {
            final mappedTarget = idToDisplay[option.targetState];
            if (mappedTarget != null) {
              option.targetState = mappedTarget;
            }
          }
          for (final transition in state.transitions) {
            final mappedTarget = idToDisplay[transition.targetState];
            if (mappedTarget != null) {
              transition.targetState = mappedTarget;
            }
          }
        }
      }

      final startDisplay = idToDisplay[rawStartState] ??
          (rawStartState.isNotEmpty ? _humanizeStateId(rawStartState) : '');

      return _FlowDraft(
        name: name,
        description: description,
        startState: startDisplay.isEmpty && states.isNotEmpty
            ? states.first.name
            : startDisplay,
        preservedYamlBlocks: preserved,
        states: states,
      );
    } catch (_) {
      return _FlowDraft(name: fallback);
    }
  }

  dynamic _yamlToPlain(dynamic value) {
    if (value is YamlMap) {
      return value.map((k, v) => MapEntry(k.toString(), _yamlToPlain(v)));
    }
    if (value is YamlList) {
      return value.map(_yamlToPlain).toList();
    }
    return value;
  }

  void _writePreservedYamlBlocks(StringBuffer buffer, _FlowDraft draft) {
    for (final entry in draft.preservedYamlBlocks.entries) {
      buffer.writeln('${entry.key}:');
      _dumpYamlValue(buffer, entry.value, 2);
      buffer.writeln();
    }
  }

  void _dumpYamlValue(StringBuffer buffer, dynamic value, int indent) {
    final pad = ' ' * indent;
    if (value is Map) {
      for (final entry in value.entries) {
        final key = entry.key.toString();
        final child = entry.value;
        if (child is Map) {
          buffer.writeln('$pad$key:');
          _dumpYamlValue(buffer, child, indent + 2);
        } else if (child is List) {
          buffer.writeln('$pad$key:');
          _dumpYamlValue(buffer, child, indent + 2);
        } else {
          buffer.writeln('$pad$key: ${_yamlScalar(child)}');
        }
      }
      return;
    }
    if (value is List) {
      for (final item in value) {
        if (item is Map || item is List) {
          buffer.writeln('$pad-');
          _dumpYamlValue(buffer, item, indent + 2);
        } else {
          buffer.writeln('$pad- ${_yamlScalar(item)}');
        }
      }
    }
  }

  String _yamlScalar(dynamic value) {
    if (value == null) {
      return 'null';
    }
    if (value is bool || value is num) {
      return value.toString();
    }
    final text = value.toString();
    if (text.isEmpty ||
        text.contains(':') ||
        text.contains('#') ||
        text.contains('"') ||
        text.contains('\n')) {
      return '"${_esc(text)}"';
    }
    return text;
  }

  String _slugify(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_\- ]'), '')
        .replaceAll(' ', '_');
  }

  String _humanizeStateId(String stateId) {
    final text = stateId.replaceAll('_', ' ').replaceAll('-', ' ').trim();
    if (text.isEmpty) {
      return 'Etapa';
    }
    final words = text.split(RegExp(r'\s+'));
    return words
        .map((word) =>
            word.isEmpty ? '' : '${word[0].toUpperCase()}${word.substring(1)}')
        .join(' ');
  }

  Map<String, String> _buildStateIdMap(List<_StateDraft> states) {
    final map = <String, String>{};
    final used = <String>{};

    for (var index = 0; index < states.length; index++) {
      final display = states[index].name.trim().isNotEmpty
          ? states[index].name.trim()
          : 'Etapa ${index + 1}';
      final base = _slugify(display).isNotEmpty
          ? _slugify(display)
          : 'etapa_${index + 1}';
      var candidate = base;
      var suffix = 2;

      while (used.contains(candidate)) {
        candidate = '${base}_$suffix';
        suffix++;
      }

      used.add(candidate);
      map[display] = candidate;
    }

    return map;
  }

  String _resolveStateId(String displayName, Map<String, String> stateMap) {
    final exact = stateMap[displayName];
    if (exact != null) {
      return exact;
    }

    final normalizedDisplay = displayName.trim().toLowerCase();
    for (final entry in stateMap.entries) {
      if (entry.key.trim().toLowerCase() == normalizedDisplay) {
        return entry.value;
      }
    }

    final fallback = _slugify(displayName);
    return fallback.isNotEmpty ? fallback : 'etapa';
  }

  String _autoOptionId(String label, int index) {
    final slug = _slugify(label);
    if (slug.isNotEmpty) {
      return slug;
    }
    return 'botao_${index + 1}';
  }

  _StateDraft? _findStateByDisplayName(_FlowDraft draft, String? displayName) {
    if (displayName == null || displayName.trim().isEmpty) {
      return null;
    }

    for (final state in draft.states) {
      if (state.name.trim().toLowerCase() == displayName.trim().toLowerCase()) {
        return state;
      }
    }

    return null;
  }

  void _handleDraftChanged() {
    final draft = _draft;
    if (draft == null) {
      setState(() {});
      return;
    }

    setState(() => _saveFeedback = null);
  }

  void _scrollSimulationToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_simulationScrollCtrl.hasClients) {
        return;
      }
      final position = _simulationScrollCtrl.position.maxScrollExtent;
      _simulationScrollCtrl.animateTo(
        position,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _resetPreview(_FlowDraft draft) {
    final startDisplay = draft.startState.isNotEmpty
        ? draft.startState
        : (draft.states.isNotEmpty ? draft.states.first.name : '');
    final startState = _findStateByDisplayName(draft, startDisplay) ??
        (draft.states.isNotEmpty ? draft.states.first : null);

    setState(() {
      _previewCurrentStep = startState?.name;
      _previewHistory = <Map<String, String>>[];
      _simulationInputCtrl.clear();
      if (startState != null && startState.message.isNotEmpty) {
        _previewHistory.add(<String, String>{
          'role': 'bot',
          'text': startState.message,
        });
      }
    });

    _scrollSimulationToBottom();
  }

  Future<void> _runSimulationMessage(_FlowDraft draft, String rawMessage) async {
    if (_sendingSimulation) {
      return;
    }

    final message = rawMessage.trim();
    if (message.isEmpty) {
      return;
    }

    setState(() {
      _sendingSimulation = true;
      _simulationInputCtrl.clear();
      _previewHistory.add(<String, String>{
        'role': 'user',
        'text': message,
      });
    });

    debugPrint('SIMULATION: Starting message send. Tenant: $_tenantId, Message: $message, Flow: ${draft.name}, Phone: $_simulationPhoneNumber');
    try {
      debugPrint('SIMULATION: Calling flowAdminService.sendSimulationMessage...');
      final result = await flowAdminService.sendSimulationMessage(
        tenantId: _tenantId,
        message: message,
        flowName: draft.name,
        phoneNumber: _simulationPhoneNumber,
        simulatedAt: DateTime.now(),
      );
      debugPrint('SIMULATION: Success. Bot response length: ${result.botResponse.length}');

      if (!mounted) {
        return;
      }

      setState(() {
        _previewHistory.add(<String, String>{
          'role': 'bot',
          'text': result.displayResponse,
          'source': result.source ?? '',
          'mode': result.responseModeLabel,
          'low_cost': result.isLowCostResponse ? '1' : '0',
        });
        if (result.state != null && result.state!.isNotEmpty) {
           _previewCurrentStep = result.state;
        }
      });
    } catch (e, stack) {
      // ignore: avoid_print
      print('SIMULATION ERROR: $e\n$stack');
      if (!mounted) {
        return;
      }
      setState(() {
        _previewHistory.add(<String, String>{
          'role': 'bot',
          'text': '⚠️ Erro na simulação!\nTenant: $_tenantId\nErro: $e',
        });
      });
    } finally {
      if (mounted) {
        setState(() => _sendingSimulation = false);
      }
      _scrollSimulationToBottom();
    }
  }

  void _previewSelectOption(_FlowDraft draft, _OptionDraft option) {
    _runSimulationMessage(draft, option.labelCtrl.text.trim());
  }

  String _toYaml(_FlowDraft draft) {
    final buffer = StringBuffer();
    final stateIdMap = _buildStateIdMap(draft.states);
    final startDisplay = draft.startState.isNotEmpty
        ? draft.startState
        : (draft.states.isNotEmpty ? draft.states.first.name : '');
    final start = _resolveStateId(startDisplay, stateIdMap);

    buffer.writeln('name: ${draft.name}');
    if (draft.description.isNotEmpty) {
      buffer.writeln('description: "${_esc(draft.description)}"');
    }
    buffer.writeln('start_state: $start');
    buffer.writeln('fallback_ai: false');
    _writePreservedYamlBlocks(buffer, draft);
    buffer.writeln('states:');

    for (final state in draft.states) {
      if (state.name.isEmpty) {
        continue;
      }

      final sourceDisplay = state.name.trim();
      final stateId = _resolveStateId(sourceDisplay, stateIdMap);
      buffer.writeln('  $stateId:');
      buffer.writeln('    display_name: "${_esc(sourceDisplay)}"');
      if (state.message.isNotEmpty) {
        buffer.writeln('    message: "${_esc(state.message)}"');
      }
      _dumpYamlValue(buffer, state.preserved, 4);
      // Acao selecionada via dropdown unico:
      // - 'handoff' (default)  -> escreve requires_handoff: true
      if (state.isCondition) {
        buffer.writeln('    kind: condition');
      }

      // - qualquer outra chave -> escreve hook.action: <chave>
      final selectedAction = state.selectedActionKey.trim();
      if (!state.isCondition) {
        if (selectedAction.isEmpty || selectedAction == _kHandoffActionKey) {
          buffer.writeln('    requires_handoff: true');
        } else {
          buffer.writeln('    hook:');
          buffer.writeln('      action: "${_esc(selectedAction)}"');
        }
      }

      final options =
          state.options.where((option) => option.labelCtrl.text.trim().isNotEmpty).toList();
      if (options.isNotEmpty) {
        buffer.writeln('    options:');
        for (var index = 0; index < options.length; index++) {
          final option = options[index];
          final optionValue = _autoOptionId(option.labelCtrl.text.trim(), index);
          buffer.writeln('      - label: "${_esc(option.labelCtrl.text.trim())}"');
          buffer.writeln('        value: "${_esc(optionValue)}"');
        }
      }

      final transitions = <_TransitionDraft>[];
      final seen = <String>{};

      for (var index = 0; index < options.length; index++) {
        final option = options[index];
        final targetDisplay = option.targetState.trim();
        if (targetDisplay.isEmpty) {
          continue;
        }
        final token = _autoOptionId(option.labelCtrl.text.trim(), index);
        if (token.isEmpty) {
          continue;
        }
        final targetId = _resolveStateId(targetDisplay, stateIdMap);
        final dedupKey = 'contains:$token->$targetId';
        if (seen.contains(dedupKey)) {
          continue;
        }
        seen.add(dedupKey);
        transitions.add(_TransitionDraft(keyword: token, targetState: targetId));
      }

      final freeTextTransitions = state.transitions
          .where((transition) =>
              transition.keywordCtrl.text.trim().isNotEmpty &&
              transition.targetState.isNotEmpty)
          .toList();

      for (final transition in freeTextTransitions) {
        final token = transition.keywordCtrl.text.trim();
        final targetId =
            _resolveStateId(transition.targetState.trim(), stateIdMap);
        final dedupKey = 'contains:$token->$targetId';
        if (seen.contains(dedupKey)) {
          continue;
        }
        seen.add(dedupKey);
        transitions.add(_TransitionDraft(keyword: token, targetState: targetId));
      }

      if (transitions.isNotEmpty) {
        buffer.writeln('    transitions:');
        final hoursCond = state.isCondition && _isHoursConditionState(state);
        for (final transition in transitions) {
          final rawKw = transition.keywordCtrl.text.trim();
          final kw = rawKw.toLowerCase();
          final String conditionExpr;
          if (hoursCond &&
              (kw == 'sim' || kw == 'yes' || kw == 'true' || kw == 'open')) {
            conditionExpr = 'business_hours:open';
          } else if (hoursCond &&
              (kw == 'nao' ||
                  kw == 'não' ||
                  kw == 'no' ||
                  kw == 'false' ||
                  kw == 'closed' ||
                  kw == 'close')) {
            conditionExpr = 'business_hours:closed';
          } else {
            conditionExpr = 'contains:${_esc(rawKw)}';
          }
          buffer.writeln('      - condition: "$conditionExpr"');
          buffer.writeln('        target_state: ${transition.targetState}');
        }
      }
    }

    return buffer.toString();
  }

  String _esc(String value) =>
      value.replaceAll('\\', '\\\\').replaceAll('"', '\\"');

  bool _isHoursConditionState(_StateDraft state) {
    final blob =
        '${state.name} ${state.message}'.toLowerCase();
    return blob.contains('horário') ||
        blob.contains('horario') ||
        blob.contains('funcionamento') ||
        blob.contains('atendimento');
  }

  Future<void> _save() async {
    final draft = _draft;
    if (draft == null) {
      return;
    }

    if (draft.name.isEmpty) {
      _showErr('O nome da automa\u00e7\u00e3o \u00e9 obrigat\u00f3rio.');
      setState(() => _saveFeedback = 'Nome obrigatório.');
      return;
    }

    if (draft.states.isEmpty) {
      _showErr('Adicione pelo menos uma etapa na automa\u00e7\u00e3o.');
      setState(() => _saveFeedback = 'Adicione ao menos uma etapa.');
      return;
    }

    final seenSteps = <String>{};
    for (final state in draft.states) {
      final stepName = state.name.trim();
      if (stepName.isEmpty) {
        _showErr('Preencha o nome de todas as etapas.');
        setState(() => _saveFeedback = 'Há etapa sem nome.');
        return;
      }
      final normalized = stepName.toLowerCase();
      if (seenSteps.contains(normalized)) {
        _showErr('Existem etapas com o mesmo nome. Use nomes diferentes.');
        setState(() => _saveFeedback = 'Há etapas com o mesmo nome.');
        return;
      }
      seenSteps.add(normalized);
    }

    for (final state in draft.states) {
      for (final option in state.options) {
        final hasLabel = option.labelCtrl.text.trim().isNotEmpty;
        if (hasLabel && option.targetState.trim().isEmpty) {
          _showErr(
            'Defina a proxima etapa para o atalho "${option.labelCtrl.text.trim()}" na etapa "${state.name}".',
          );
          setState(() => _saveFeedback = 'Há atalho sem próxima etapa.');
          return;
        }
      }
    }

    setState(() => _saving = true);
    try {
      await flowAdminService.saveFlowYaml(
        flowName: draft.name,
        yamlContent: _toYaml(draft),
      );
      await flowAdminService.reloadFlows();
      await _reloadFlows();
      if (!mounted) {
        return;
      }
      _resetPreview(draft);
      final messenger = ScaffoldMessenger.of(context);
      try {
        final detail = await flowAdminService.getFlowDetail(draft.name);
        if (mounted) {
          setState(() => _draftDetail = detail);
        }
      } catch (_) {
        // silent: snapshot indicator stays stale until next open
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text('Automa\u00e7\u00e3o "${humanizeFlowName(draft.name)}" salva com sucesso!'),
          backgroundColor: _kSuccess,
        ),
      );
      if (mounted) {
        setState(() => _saveFeedback = 'Salva');
      }
    } catch (error) {
      if (mounted) {
        setState(() => _saveFeedback = 'Falha ao salvar');
        _showErr('Erro ao salvar: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _restoreFlowToBase() async {
    final draft = _draft;
    if (draft == null) return;
    final detail = _draftDetail;
    if (detail == null || !detail.hasBaseSnapshot) {
      _showErr('Nao existe versao base salva para este fluxo.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _RestoreBaseDialog(flowName: draft.name),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _restoring = true);
    try {
      final restoredYaml = await flowAdminService.restoreBase(draft.name);
      await flowAdminService.reloadFlows();
      if (!mounted) return;
      final parsed = _parseYaml(draft.name, restoredYaml);
      final updatedDetail = await flowAdminService.getFlowDetail(draft.name);
      if (!mounted) return;
      setState(() {
        _draft?.dispose();
        _draft = parsed;
        _draftDetail = updatedDetail;
      });
      _resetPreview(parsed);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Automa\u00e7\u00e3o "${humanizeFlowName(draft.name)}" restaurada para a vers\u00e3o base.'),
          backgroundColor: _kSuccess,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      _showErr('Erro ao restaurar base: $error');
    } finally {
      if (mounted) {
        setState(() => _restoring = false);
      }
    }
  }

  Future<void> _toggleAi(bool enabled) async {
    final previousValue = _aiEnabled;
    setState(() => _aiEnabled = enabled);
    try {
      final updated = await tenantService.toggleAi(_tenantId, enabled);
      if (!mounted) {
        return;
      }
      setState(() => _aiEnabled = updated.aiEnabled);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _aiEnabled = previousValue);
      _showErr('Erro ao atualizar IA: $error');
    }
  }

  String _normalizeFlowName(String value) {
    final cleaned =
        value.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_\- ]'), '');
    return cleaned.replaceAll(' ', '_');
  }

  List<_StateDraft> _buildBlankStates() {
    return <_StateDraft>[
      _StateDraft(
        name: 'Mensagem inicial',
        expanded: true,
      ),
    ];
  }

  String _templateLabel(String template) {
    switch (template) {
      case 'faq_loja':
        return 'FAQ Loja';
      case 'restaurante':
        return 'Restaurante';
      case 'agendamento':
        return 'Agendamento';
      default:
        return 'Modelo personalizado';
    }
  }

  String _templateDescription(String template) {
    switch (template) {
      case 'faq_loja':
        return 'Cria uma base com perguntas frequentes, opcoes de atendimento e encaminhamento para humano.';
      case 'restaurante':
        return 'Sugere um fluxo inicial com cardapio, horario de funcionamento e pedido.';
      case 'agendamento':
        return 'Monta um rascunho com marcacao de horario, disponibilidade e encaminhamento.';
      default:
        return 'Preenche um fluxo inicial para voce editar depois.';
    }
  }

  List<_StateDraft> _buildTemplateStates(String template) {
    if (template == 'faq_loja') {
      return <_StateDraft>[
        _StateDraft(
          name: 'Mensagem inicial',
          message: 'Aqui estao algumas duvidas comuns. Escolha uma opcao:',
          expanded: true,
          options: <_OptionDraft>[
            _OptionDraft(
              label: 'Prazo de entrega',
              targetState: 'Prazo de entrega',
            ),
            _OptionDraft(
              label: 'Formas de pagamento',
              targetState: 'Formas de pagamento',
            ),
            _OptionDraft(
              label: 'Falar com atendente',
              targetState: 'Atendente humano',
            ),
          ],
        ),
        _StateDraft(
          name: 'Prazo de entrega',
          message: 'Nossos prazos de entrega sao de 3 a 7 dias uteis.',
        ),
        _StateDraft(
          name: 'Formas de pagamento',
          message: 'Aceitamos PIX, cartao e dinheiro.',
        ),
        _StateDraft(
          name: 'Atendente humano',
          message: 'Perfeito! Vou encaminhar sua conversa para um atendente.',
          requiresHandoff: true,
        ),
      ];
    }

    if (template == 'restaurante') {
      return <_StateDraft>[
        _StateDraft(
          name: 'Mensagem inicial',
          message: 'Bem-vindo! Como posso ajudar hoje?',
          expanded: true,
          options: <_OptionDraft>[
            _OptionDraft(label: 'Cardapio', targetState: 'Cardapio'),
            _OptionDraft(
              label: 'Horario de funcionamento',
              targetState: 'Horario de funcionamento',
            ),
            _OptionDraft(label: 'Fazer pedido', targetState: 'Fazer pedido'),
            _OptionDraft(
              label: 'Falar com atendente',
              targetState: 'Atendente humano',
            ),
          ],
        ),
        _StateDraft(
          name: 'Cardapio',
          message: 'Temos pratos executivos, lanches e bebidas.',
        ),
        _StateDraft(
          name: 'Horario de funcionamento',
          message: 'Funcionamos todos os dias, das 11h as 23h.',
        ),
        _StateDraft(
          name: 'Fazer pedido',
          message: 'Me diga o que voce deseja pedir para eu te ajudar.',
        ),
        _StateDraft(
          name: 'Atendente humano',
          message: 'Vou encaminhar voce para o atendimento humano.',
          requiresHandoff: true,
        ),
      ];
    }

    if (template == 'agendamento') {
      return <_StateDraft>[
        _StateDraft(
          name: 'Mensagem inicial',
          message: 'Oi! Voce quer marcar um horario?',
          expanded: true,
          options: <_OptionDraft>[
            _OptionDraft(
              label: 'Marcar horario',
              targetState: 'Marcar horario',
            ),
            _OptionDraft(
              label: 'Ver horarios disponiveis',
              targetState: 'Horarios disponiveis',
            ),
            _OptionDraft(
              label: 'Falar com atendente',
              targetState: 'Atendente humano',
            ),
          ],
        ),
        _StateDraft(
          name: 'Marcar horario',
          message: 'Perfeito. Qual dia e horario voce prefere?',
        ),
        _StateDraft(
          name: 'Horarios disponiveis',
          message: 'Temos horarios disponiveis de segunda a sexta.',
        ),
        _StateDraft(
          name: 'Atendente humano',
          message: 'Vou te encaminhar para um atendente finalizar o agendamento.',
          requiresHandoff: true,
        ),
      ];
    }

    return <_StateDraft>[
      _StateDraft(
        name: 'Mensagem inicial',
        message: 'Ola! Como posso ajudar voce hoje?',
        expanded: true,
        options: <_OptionDraft>[
          _OptionDraft(
            label: 'Falar com atendente',
            targetState: 'Atendente humano',
          ),
        ],
      ),
      _StateDraft(
        name: 'Atendente humano',
        message: 'Perfeito, vou encaminhar para nossa equipe.',
        requiresHandoff: true,
      ),
    ];
  }

  void _showGuidedFlowDialog() {
    final nameCtrl = TextEditingController();
    var selectedTemplate = 'faq_loja';
    var startFromScratch = true;
    String? nameError;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: _kCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          title: const Text(
            'Nova automa\u00e7\u00e3o',
            style: TextStyle(color: _kText, fontWeight: FontWeight.w600),
          ),
          content: SizedBox(
            width: 560,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Defina um nome e escolha como quer começar. Você pode montar tudo do zero ou usar um modelo apenas para adiantar a estrutura inicial.',
                  style: TextStyle(color: _kMuted, fontSize: 13, height: 1.45),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  style: const TextStyle(color: _kText),
                  onChanged: (_) {
                    if (nameError != null) {
                      setDialogState(() => nameError = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: 'Nome da automa\u00e7\u00e3o',
                    hintText: 'ex: atendimento_loja',
                    errorText: nameError,
                    labelStyle: const TextStyle(color: _kMuted),
                    hintStyle: const TextStyle(color: _kSubtle),
                    enabledBorder: OutlineInputBorder(
                      borderSide: const BorderSide(color: _kBorder),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: const BorderSide(color: _kAccent),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    errorBorder: OutlineInputBorder(
                      borderSide: const BorderSide(color: _kDanger),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    focusedErrorBorder: OutlineInputBorder(
                      borderSide: const BorderSide(color: _kDanger),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _kSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _kBorder),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: const Color(0x1FF5A623),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.auto_fix_high_rounded,
                          color: _kAccentSoft,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Começar do zero',
                              style: TextStyle(
                                color: _kText,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              startFromScratch
                                  ? 'Vamos abrir uma automação com uma etapa inicial vazia para você definir mensagem, respostas e próximos passos do seu jeito.'
                                  : 'Desative esta opção se quiser usar um modelo pronto como ponto de partida.',
                              style: const TextStyle(
                                color: _kMuted,
                                fontSize: 12,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Switch(
                        value: startFromScratch,
                        activeTrackColor: _kAccent,
                        onChanged: (value) {
                          setDialogState(() => startFromScratch = value);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: startFromScratch
                      ? Container(
                          key: const ValueKey('scratch-mode'),
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _kSurface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _kBorder),
                          ),
                          child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.edit_note_rounded,
                                color: _kAccentSoft,
                                size: 18,
                              ),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Você vai começar com uma etapa inicial em branco. Depois, preencha a mensagem, adicione atalhos opcionais e ligue a etapa aos próximos passos.',
                                  style: TextStyle(
                                    color: _kMuted,
                                    fontSize: 12,
                                    height: 1.45,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : Container(
                          key: const ValueKey('template-mode'),
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _kSurface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _kBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Modelo inicial do fluxo',
                                style: TextStyle(
                                  color: _kText,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Este dropdown serve apenas para adiantar o primeiro rascunho. Depois voce pode editar, remover ou renomear todas as etapas livremente.',
                                style: TextStyle(
                                  color: _kMuted,
                                  fontSize: 12,
                                  height: 1.45,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                decoration: BoxDecoration(
                                  color: _kInput,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: _kBorder),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: selectedTemplate,
                                    dropdownColor: _kCard,
                                    style: const TextStyle(
                                      color: _kText,
                                      fontSize: 13,
                                    ),
                                    isExpanded: true,
                                    items: const [
                                      DropdownMenuItem(
                                        value: 'faq_loja',
                                        child: Text('FAQ Loja'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'restaurante',
                                        child: Text('Restaurante'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'agendamento',
                                        child: Text('Agendamento'),
                                      ),
                                    ],
                                    onChanged: (value) {
                                      if (value == null) {
                                        return;
                                      }
                                      setDialogState(() => selectedTemplate = value);
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: _kCard,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: _kBorder),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.info_outline_rounded,
                                      color: _kAccentSoft,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _templateLabel(selectedTemplate),
                                            style: const TextStyle(
                                              color: _kText,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            _templateDescription(selectedTemplate),
                                            style: const TextStyle(
                                              color: _kMuted,
                                              fontSize: 12,
                                              height: 1.45,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar', style: TextStyle(color: _kMuted)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _kAccent,
                foregroundColor: _kOnAccent,
              ),
              onPressed: () async {
                final name = _normalizeFlowName(nameCtrl.text);
                if (name.isEmpty) {
                  setDialogState(
                    () => nameError = 'Informe um nome para continuar.',
                  );
                  return;
                }

                final states = startFromScratch
                    ? _buildBlankStates()
                    : _buildTemplateStates(selectedTemplate);
                Navigator.pop(ctx);
                setState(() {
                  _draft?.dispose();
                  _draft = _FlowDraft(
                    name: name,
                    description: startFromScratch
                        ? ''
                        : 'Automa\u00e7\u00e3o criada com assistente visual',
                    startState: states.isNotEmpty ? states.first.name : '',
                    states: states,
                  );
                  _selectedFlowName = name;
                  _compactEditorOpen = true;
                  _loadingDraft = false;
                  _draftError = null;
                  _draftDetail = null;
                });

                final draft = _draft;
                if (draft != null) {
                  _resetPreview(draft);
                }
              },
              child: Text(
                startFromScratch
                    ? 'Criar do zero'
                    : 'Usar modelo e criar',
              ),
            ),
          ],
        ),
      ),
    ).whenComplete(nameCtrl.dispose);
  }

  void _showNewFlowDialog() {
    _showGuidedFlowDialog();
  }

  Future<void> _openCurrentDraftTestDialog() async {
    final draft = _draft;
    if (draft == null) return;
    await _showAutomationDialog(
      title: 'Testar automa\u00e7\u00e3o',
      subtitle: humanizeFlowName(draft.name),
      width: 960,
      height: 760,
      child: _FlowTestView(draft: draft),
    );
  }

  Future<void> _openFlowTestDialog(String name) async {
    await _selectFlow(name);
    final draft = _draft;
    if (!mounted || draft == null) {
      return;
    }
    await _showAutomationDialog(
      title: 'Testar automa\u00e7\u00e3o',
      subtitle: humanizeFlowName(draft.name),
      width: 960,
      height: 760,
      child: _FlowTestView(draft: draft),
    );
  }

  Future<void> _showAutomationDialog({
    required String title,
    required String subtitle,
    required Widget child,
    required double width,
    required double height,
  }) {
    return showDialog<void>(
      context: context,
      builder: (ctx) {
        return Dialog(
          insetPadding: EdgeInsets.zero,
          backgroundColor: Colors.transparent,
          child: Container(
            width: double.infinity,
            height: double.infinity,
            decoration: const BoxDecoration(
              color: _kSurface,
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 18, 14, 18),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: _kBorder)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                color: _kText,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              subtitle,
                              style: const TextStyle(
                                color: _kMuted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded, color: _kMuted),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: child,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showErr(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: _kDanger),
    );
  }

  @override
  Widget build(BuildContext context) {
    final split = MediaQuery.sizeOf(context).width >= _kSplit;
    final Widget body;
    if (split) {
      body = Row(
        children: [
          SizedBox(width: 292, child: _buildListPane()),
          Container(width: 1, color: AppColors.divider),
          Expanded(child: _buildEditorPane(showBack: false)),
        ],
      );
    } else if (_compactEditorOpen &&
        (_draft != null || _loadingDraft || _draftError != null)) {
      body = _buildEditorPane(showBack: true);
    } else {
      body = _buildListPane();
    }

    final content = PremiumPageBackground(
      intensity: AmbientIntensity.soft,
      child: body,
    );

    if (widget.embedded) {
      return content;
    }

    return Scaffold(
      backgroundColor: _kBg,
      body: content,
    );
  }

  Widget _buildListPane() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (!widget.embedded) ...[
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back_rounded, color: _kMuted),
                    ),
                  ],
                  const Expanded(
                    child: Text(
                      'Automações',
                      style: TextStyle(
                        color: _kText,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed:
                        _isSystemAdminHomeContext ? null : _showNewFlowDialog,
                    style: FilledButton.styleFrom(
                      backgroundColor: _kAccent,
                      foregroundColor: _kOnAccent,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Nova'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _buildAiConfigCard(),
              const SizedBox(height: 10),
              TextField(
                controller: _flowSearchCtrl,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: _kText, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Buscar por nome ou descrição',
                  hintStyle: const TextStyle(color: _kSubtle, fontSize: 12),
                  prefixIcon: const Icon(Icons.search_rounded, color: _kMuted, size: 18),
                  isDense: true,
                  filled: true,
                  fillColor: _kInput,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: _kBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: _kBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: _kAccent),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  PremiumFilterChip(
                    label: 'Todos',
                    selected: _automationFilter == 'all',
                    onTap: () => setState(() => _automationFilter = 'all'),
                  ),
                  PremiumFilterChip(
                    label: 'IA habilitada',
                    icon: Icons.auto_awesome_rounded,
                    selected: _automationFilter == 'ai',
                    onTap: () => setState(() => _automationFilter = 'ai'),
                  ),
                  PremiumFilterChip(
                    label: 'Com início',
                    icon: Icons.flag_outlined,
                    selected: _automationFilter == 'start',
                    onTap: () => setState(() => _automationFilter = 'start'),
                  ),
                  PremiumFilterChip(
                    label: 'Recentes',
                    icon: Icons.schedule_rounded,
                    selected: _automationFilter == 'recent',
                    onTap: () => setState(() => _automationFilter = 'recent'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: _kBorder),
        Expanded(child: _buildAutomationListBody()),
      ],
    );
  }

  Widget _buildEditorPane({required bool showBack}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showBack)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 12, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _compactEditorOpen = false),
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('Voltar'),
                style: TextButton.styleFrom(foregroundColor: _kText),
              ),
            ),
          ),
        Expanded(child: _buildEditorBody()),
      ],
    );
  }

  Widget _buildEditorBody() {
    if (_isSystemAdminHomeContext) {
      return _buildListPlaceholder(
        icon: Icons.apartment_rounded,
        title: 'Selecione uma empresa',
        message:
            'O tenant de sistema não possui automações próprias. Escolha uma empresa em Clientes para editar ou testar fluxos.',
      );
    }
    if (_loadingDraft) {
      return const _AutomationsSkeleton();
    }
    if (_draftError != null) {
      return _AutomationsInlineError(
        message: _draftError!,
        onRetry: _selectedFlowName == null
            ? _reloadFlows
            : () => _selectFlow(_selectedFlowName!, openCompact: false),
      );
    }
    final draft = _draft;
    if (draft == null) {
      return _buildListPlaceholder(
        icon: Icons.account_tree_outlined,
        title: 'Selecione uma automação',
        message: 'Escolha um fluxo à esquerda para ver a estrutura e editar as etapas.',
      );
    }
    return _FlowEditorView(
      key: ValueKey('editor-${draft.name}'),
      draft: draft,
      saving: _saving,
      onSave: _save,
      autoOptionId: _autoOptionId,
      onChanged: _handleDraftChanged,
      hasBaseSnapshot: _draftDetail?.hasBaseSnapshot ?? false,
      isBaseVersion: _draftDetail?.isBaseVersion ?? true,
      restoring: _restoring,
      isCreating: _draftDetail == null,
      onRestoreBase:
          (_draftDetail?.hasBaseSnapshot ?? false) ? _restoreFlowToBase : null,
      onTest: _openCurrentDraftTestDialog,
      saveFeedback: _saveFeedback,
    );
  }

  Widget _buildAutomationListBody() {
    if (_isSystemAdminHomeContext) {
      return _buildListPlaceholder(
        icon: Icons.apartment_rounded,
        title: 'Selecione uma empresa',
        message:
            'O tenant de sistema n\u00e3o possui automa\u00e7\u00f5es pr\u00f3prias. Escolha uma empresa em Clientes para editar ou testar fluxos.',
      );
    }

    if (_loadingFlows) {
      return const _AutomationsSkeleton();
    }

    if (_flowsError != null) {
      return _AutomationsInlineError(
        message: _flowsError!,
        onRetry: _reloadFlows,
      );
    }

    final rows = _buildAutomationRows();
    if (rows.isEmpty) {
      final searching = _flowSearchCtrl.text.trim().isNotEmpty;
      return _buildListPlaceholder(
        icon: searching ? Icons.search_off_rounded : Icons.account_tree_outlined,
        title: searching
            ? 'Nenhuma automação encontrada'
            : 'Nenhuma automação criada',
        message: searching
            ? 'Ajuste a busca. Ela filtra nome e descrição já carregados.'
            : 'Use o botão Nova para criar o primeiro fluxo do atendimento.',
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
      children: rows,
    );
  }

  List<Widget> _buildAutomationRows() {
    final query = _flowSearchCtrl.text.trim().toLowerCase();
    final visibleFlows = _flows.where((flow) {
      final matchesFilter = switch (_automationFilter) {
        'ai' => _aiEnabled,
        'start' => (flow.startState ?? '').trim().isNotEmpty,
        _ => true,
      };
      if (!matchesFilter) return false;
      if (query.isEmpty) return true;
      final name = flow.name.toLowerCase();
      final human = humanizeFlowName(flow.name).toLowerCase();
      final desc = (flow.description ?? '').toLowerCase();
      return name.contains(query) || human.contains(query) || desc.contains(query);
    }).toList();
    if (_automationFilter == 'recent') {
      visibleFlows.sort((a, b) => b.name.compareTo(a.name));
    }

    return <Widget>[
      for (final flow in visibleFlows)
        _FlowListItem(
          flow: flow,
          selected: flow.name == _selectedFlowName,
          onSelect: () => _selectFlow(flow.name),
          onEdit: () => _selectFlow(flow.name),
          onTest: () => _openFlowTestDialog(flow.name),
        ),
    ];
  }

  Widget _buildListPlaceholder({
    required IconData icon,
    required String title,
    required String message,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: _kCard,
                shape: BoxShape.circle,
                border: Border.all(color: _kBorder),
              ),
              child: Icon(icon, size: 28, color: _kAccentSoft),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _kText,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _kMuted,
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAiConfigCard() {
    final statusLabel = _isSystemAdminHomeContext
        ? 'Selecione uma empresa'
        : (_aiEnabled ? 'IA ativa' : 'IA desligada');

    return Container(
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _aiEnabled
              ? AppColors.accentPurple.withValues(alpha: 0.35)
              : _kBorder,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
      child: Row(
        children: [
          Icon(
            Icons.auto_awesome_rounded,
            color: _aiEnabled ? AppColors.accentPurple : _kMuted,
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'IA do atendimento',
                  style: TextStyle(
                    color: _kText,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  statusLabel,
                  style: TextStyle(
                    color: _aiEnabled ? AppColors.accentPurple : _kMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: _aiEnabled,
            activeTrackColor: AppColors.accentPurple,
            onChanged: _isSystemAdminHomeContext ? null : _toggleAi,
          ),
        ],
      ),
    );
  }

  // Replaced by _FlowTestView dialog; kept for possible inline editor layout.
  // ignore: unused_element
  Widget _buildInsightsPanel(_FlowDraft draft) {
    return Container(
      color: _kSurface,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _kBorder)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Testes',
                  style: TextStyle(
                    color: _kText,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              _rightPanelTab == 0 ? _kAccentSoft : _kCard,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => setState(() => _rightPanelTab = 0),
                        child: const Text('Teste'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              _rightPanelTab == 1 ? _kAccentSoft : _kCard,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => setState(() => _rightPanelTab = 1),
                        child: const Text('Mapa da automa\u00e7\u00e3o'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _rightPanelTab == 0
                ? _buildPreviewPanel(draft)
                : _buildFlowVisualizationPanel(draft),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewPanel(_FlowDraft draft) {
    final current = _findStateByDisplayName(draft, _previewCurrentStep) ??
        (draft.states.isNotEmpty ? draft.states.first : null);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Envie uma mensagem para validar a conversa.',
                  style: TextStyle(color: _kMuted, fontSize: 12),
                ),
              ),
              _SmallBtn(
                icon: Icons.refresh_rounded,
                tooltip: 'Reiniciar simulacao',
                onTap: () => _resetPreview(draft),
              ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _kSubCard,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _kBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: _kCard,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _kBorder),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Spacer(),
                      const Text(
                        'Pr\u00e9via da automa\u00e7\u00e3o',
                        style: TextStyle(
                          color: _kMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: () {
                          setState(() {
                            _simulationPhoneNumber =
                                'sim-${DateTime.now().millisecondsSinceEpoch}';
                          });
                          _resetPreview(draft);
                        },
                        child: const Row(
                          children: [
                            Icon(Icons.refresh, size: 12, color: _kAccent),
                            SizedBox(width: 4),
                            Text(
                              'Reiniciar',
                              style: TextStyle(color: _kAccent, fontSize: 10),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF07111F),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _kBorder),
                    ),
                    child: _previewHistory.isEmpty
                        ? const Center(
                            child: Text(
                              'Nenhuma mensagem ainda.\nDigite abaixo para testar.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _kMuted,
                                fontSize: 12,
                                height: 1.5,
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: _simulationScrollCtrl,
                            itemCount: _previewHistory.length,
                            itemBuilder: (_, index) {
                              return _SimulationChatBubble(
                                row: _previewHistory[index],
                              );
                            },
                          ),
                  ),
                ),
                if (current != null) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: current.options
                        .where((option) => option.labelCtrl.text.trim().isNotEmpty)
                        .map(
                          (option) => OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _kAccentSoft,
                              side: const BorderSide(color: _kAccentSoft),
                            ),
                            onPressed: option.targetState.trim().isEmpty
                                ? null
                                : () => _previewSelectOption(draft, option),
                            child: Text(option.labelCtrl.text.trim()),
                          ),
                        )
                        .toList(),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _simulationInputCtrl,
                        style: const TextStyle(color: _kText, fontSize: 12),
                        onSubmitted: (_) =>
                            _runSimulationMessage(draft, _simulationInputCtrl.text),
                        decoration: InputDecoration(
                          hintText: 'Digite uma mensagem como cliente',
                          hintStyle:
                              const TextStyle(color: _kSubtle, fontSize: 12),
                          filled: true,
                          fillColor: _kInput,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: _kBorder),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: _kBorder),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: _kAccent),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _kAccentSoft,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                      ),
                      onPressed: _sendingSimulation
                          ? null
                          : () =>
                              _runSimulationMessage(draft, _simulationInputCtrl.text),
                      icon: _sendingSimulation
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 16),
                      label: Text(_sendingSimulation ? 'Enviando' : 'Enviar'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFlowVisualizationPanel(_FlowDraft draft) {
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: draft.states.length,
      itemBuilder: (_, index) {
        final state = draft.states[index];
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _kCard,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _kBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                state.name,
                style: const TextStyle(
                  color: _kText,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (state.message.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  state.message,
                  style: const TextStyle(color: _kMuted, fontSize: 12),
                ),
              ],
              const SizedBox(height: 8),
              ...state.options
                  .where((option) => option.labelCtrl.text.trim().isNotEmpty)
                  .map(
                    (option) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          const Text('- ', style: TextStyle(color: _kSubtle)),
                          Expanded(
                            child: Text(
                              '[${option.labelCtrl.text.trim()}] -> ${option.targetState.isNotEmpty ? option.targetState : 'Sem destino'}',
                              style: const TextStyle(
                                color: _kText,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

// ── Bolha de chat do simulador com chip de origem (roteiro / IA) ─────────────

class _SimulationChatBubble extends StatelessWidget {
  const _SimulationChatBubble({required this.row});

  final Map<String, String> row;

  @override
  Widget build(BuildContext context) {
    final isUser = row['role'] == 'user';
    final mode = row['mode']?.trim() ?? '';
    final lowCost = row['low_cost'] == '1';
    final time = row['time']?.trim() ?? '';
    final bubble = isUser ? AppColors.whatsappReply : AppColors.whatsappBubble;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment:
            isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Container(
            constraints: const BoxConstraints(maxWidth: 280),
            margin: const EdgeInsets.only(bottom: 2),
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
            decoration: BoxDecoration(
              color: bubble,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(12),
                topRight: const Radius.circular(12),
                bottomLeft: Radius.circular(isUser ? 12 : 3),
                bottomRight: Radius.circular(isUser ? 3 : 12),
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    row['text'] ?? '',
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  time.isEmpty ? '--:--' : time,
                  style: TextStyle(
                    color: AppColors.text.withValues(alpha: 0.55),
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          if (!isUser && mode.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8, top: 2),
              child: _SimulationModeChip(
                label: mode,
                lowCost: lowCost,
              ),
            )
          else
            const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _SimulationModeChip extends StatelessWidget {
  const _SimulationModeChip({
    required this.label,
    required this.lowCost,
  });

  final String label;
  final bool lowCost;

  @override
  Widget build(BuildContext context) {
    final bg = lowCost
        ? _kSuccess.withValues(alpha: 0.15)
        : _kAccent.withValues(alpha: 0.15);
    final fg = lowCost ? _kSuccess : _kAccentSoft;
    final icon = lowCost ? Icons.savings_outlined : Icons.auto_awesome_rounded;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Flow test view (self-contained simulation panel) ─────────────────────────

class _FlowTestView extends StatefulWidget {
  const _FlowTestView({required this.draft});

  final _FlowDraft draft;

  @override
  State<_FlowTestView> createState() => _FlowTestViewState();
}

class _FlowTestViewState extends State<_FlowTestView> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  bool _sending = false;
  int _tab = 0;
  String? _currentStep; // ignore: unused_field — atualizado no envio; path usa _pathTrace
  List<Map<String, String>> _history = <Map<String, String>>[];
  final List<String> _pathTrace = <String>[];
  List<String> _quickReplies = <String>[];
  bool _waitingForFirstMessage = true; // ignore: unused_field
  /// Dia/horário isolado para homologar expediente (não afeta produção).
  TimeOfDay _simTime = const TimeOfDay(hour: 14, minute: 0);
  int _simWeekday = DateTime.tuesday; // 1=seg … 7=dom

  @override
  void initState() {
    super.initState();
    _resetPreview();
  }

  DateTime get _simulatedAt {
    final now = DateTime.now();
    final todayWeekday = now.weekday;
    final delta = _simWeekday - todayWeekday;
    final day = now.add(Duration(days: delta));
    return DateTime(day.year, day.month, day.day, _simTime.hour, _simTime.minute);
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _resetPreview() {
    final draft = widget.draft;
    final startDisplay = draft.startState.isNotEmpty
        ? draft.startState
        : (draft.states.isNotEmpty ? draft.states.first.name : '');
    final startState = _findState(startDisplay) ??
        (draft.states.isNotEmpty ? draft.states.first : null);
    setState(() {
      _currentStep = startState?.name;
      _history = <Map<String, String>>[];
      _quickReplies = startState == null
          ? <String>[]
          : startState.options
              .map((o) => o.labelCtrl.text.trim())
              .where((l) => l.isNotEmpty)
              .toList();
      _pathTrace
        ..clear()
        ..addAll(startState == null ? const <String>[] : <String>[startState.name]);
      _waitingForFirstMessage = true;
      _inputCtrl.clear();
    });
    _scrollToBottom();
  }

  _StateDraft? _findState(String? displayName) {
    if (displayName == null || displayName.trim().isEmpty) return null;
    for (final state in widget.draft.states) {
      if (state.name.trim().toLowerCase() == displayName.trim().toLowerCase()) {
        return state;
      }
    }
    return null;
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  bool _matches(String message, String candidate) {
    final m = message.trim().toLowerCase();
    final c = candidate.trim().toLowerCase();
    if (m.isEmpty || c.isEmpty) return false;
    return m == c || m.contains(c);
  }

  String _autoId(String label, int index) {
    final slug = label
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_\- ]'), '')
        .replaceAll(' ', '_');
    return slug.isNotEmpty ? slug : 'botao_${index + 1}';
  }

  // Local transition helpers kept for offline fallback experiments.
  // ignore: unused_element
  _StateDraft? _nextState(_StateDraft current, String message) {
    // Check option transitions first
    for (var i = 0; i < current.options.length; i++) {
      final opt = current.options[i];
      final target = opt.targetState.trim();
      if (target.isEmpty) continue;
      final label = opt.labelCtrl.text.trim();
      final token = _autoId(label, i);
      if (_matches(message, label) || _matches(message, token)) {
        return _findState(target);
      }
    }
    // Check keyword transitions; hold wildcard (*) as last resort
    _StateDraft? wildcardTarget;
    for (final t in current.transitions) {
      final target = t.targetState.trim();
      if (target.isEmpty) continue;
      final kw = t.keywordCtrl.text.trim();
      if (kw == '*') {
        wildcardTarget ??= _findState(target);
        continue;
      }
      if (_matches(message, kw)) return _findState(target);
    }
    return wildcardTarget;
  }

  // ignore: unused_element
  String _fallback(_StateDraft current, String message) {
    if (current.requiresHandoff) {
      return 'Esta etapa encaminha a conversa para um atendente humano.';
    }
    final hasRoutes = current.options.any(
          (o) =>
              o.labelCtrl.text.trim().isNotEmpty &&
              o.targetState.trim().isNotEmpty,
        ) ||
        current.transitions.any(
          (t) =>
              t.keywordCtrl.text.trim().isNotEmpty &&
              t.targetState.trim().isNotEmpty,
        );
    if (hasRoutes) {
      return 'Nenhuma pr\u00f3xima etapa encontrada para "$message". Tente outra palavra-chave.';
    }
    return 'Esta etapa n\u00e3o possui pr\u00f3ximos passos configurados.';
  }

  Future<void> _send(String rawMessage) async {
    if (_sending) return;
    final message = rawMessage.trim();
    if (message.isEmpty) return;
    
    final stamp =
        '${_simTime.hour.toString().padLeft(2, '0')}:${_simTime.minute.toString().padLeft(2, '0')}';
    setState(() {
      _sending = true;
      _inputCtrl.clear();
      _history.add(<String, String>{
        'role': 'user',
        'text': message,
        'time': stamp,
      });
    });

    try {
      final tenantId = authService.tenantId ?? 'default';
      final result = await flowAdminService.sendSimulationMessage(
        tenantId: tenantId,
        message: message,
        flowName: widget.draft.name,
        phoneNumber: 'sim-${DateTime.now().millisecondsSinceEpoch}',
        simulatedAt: _simulatedAt,
      );

      if (!mounted) return;
      final metaOpts = result.metadata['options'];
      final labels = <String>[];
      if (metaOpts is List) {
        for (final item in metaOpts) {
          if (item is Map && item['label'] != null) {
            final label = item['label'].toString().trim();
            if (label.isNotEmpty) labels.add(label);
          }
        }
      }
      if (labels.isEmpty && result.state != null) {
        final st = _findState(result.state);
        if (st != null) {
          labels.addAll(
            st.options
                .map((o) => o.labelCtrl.text.trim())
                .where((l) => l.isNotEmpty),
          );
        }
      }
      setState(() {
        _history.add(<String, String>{
          'role': 'bot',
          'text': result.displayResponse,
          'source': result.source ?? '',
          'mode': result.responseModeLabel,
          'low_cost': result.isLowCostResponse ? '1' : '0',
          'time': stamp,
        });
        _quickReplies = labels;
        if (result.state != null && result.state!.isNotEmpty) {
          _currentStep = result.state;
          if (_pathTrace.isEmpty || _pathTrace.last != result.state) {
            _pathTrace.add(result.state!);
          }
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _history.add(<String, String>{
          'role': 'bot',
          'text': '⚠️ Erro na simulação!\nErro: $e',
          'time': stamp,
        });
      });
    } finally {
      if (mounted) setState(() => _sending = false);
      _scrollToBottom();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _kSurface,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _kBorder)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Testes',
                  style: TextStyle(
                    color: _kText,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: _simWeekday,
                        isExpanded: true,
                        dropdownColor: _kCard,
                        decoration: const InputDecoration(
                          labelText: 'Dia',
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        ),
                        items: const [
                          DropdownMenuItem(value: 1, child: Text('Seg')),
                          DropdownMenuItem(value: 2, child: Text('Ter')),
                          DropdownMenuItem(value: 3, child: Text('Qua')),
                          DropdownMenuItem(value: 4, child: Text('Qui')),
                          DropdownMenuItem(value: 5, child: Text('Sex')),
                          DropdownMenuItem(value: 6, child: Text('Sáb')),
                          DropdownMenuItem(value: 7, child: Text('Dom')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _simWeekday = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: _simTime,
                        );
                        if (picked != null) setState(() => _simTime = picked);
                      },
                      icon: const Icon(Icons.schedule_rounded, size: 16),
                      label: Text(
                        '${_simTime.hour.toString().padLeft(2, '0')}:${_simTime.minute.toString().padLeft(2, '0')}',
                      ),
                    ),
                  ],
                ),
                if (_pathTrace.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (var i = 0; i < _pathTrace.length; i++)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          backgroundColor: i == _pathTrace.length - 1
                              ? const Color(0xFF214537)
                              : _kCard,
                          label: Text(
                            _pathTrace[i],
                            style: TextStyle(
                              color: i == _pathTrace.length - 1
                                  ? const Color(0xFF8AFAD0)
                                  : _kMuted,
                              fontSize: 11,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _tab == 0 ? _kAccentSoft : _kCard,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => setState(() => _tab = 0),
                        child: const Text('Teste'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _tab == 1 ? _kAccentSoft : _kCard,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => setState(() => _tab = 1),
                        child: const Text('Mapa da automa\u00e7\u00e3o'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _tab == 0 ? _buildChat() : _buildMap(),
          ),
        ],
      ),
    );
  }

  Widget _buildChat() {
    return Column(
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.warningSurface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
          ),
          child: const Row(
            children: [
              Icon(Icons.science_outlined, size: 16, color: AppColors.warning),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Simulação isolada — sem envio real, cobrança ou alteração de conversas.',
                  style: TextStyle(color: AppColors.warning, fontSize: 11, height: 1.3),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            decoration: BoxDecoration(
              color: AppColors.whatsappPattern,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _kBorder),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  color: const Color(0xFF1F2C2A),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        radius: 16,
                        backgroundColor: AppColors.primaryMuted,
                        child: Icon(Icons.storefront_rounded, size: 16, color: AppColors.primary),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pizzaria Bella Massa',
                              style: TextStyle(
                                color: AppColors.text,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Simulação · online',
                              style: TextStyle(color: AppColors.success, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      _SmallBtn(
                        icon: Icons.refresh_rounded,
                        tooltip: 'Reiniciar simulação',
                        onTap: _resetPreview,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      color: AppColors.whatsappPattern,
                    ),
                    child: _history.isEmpty
                        ? const Center(
                            child: Text(
                              'Nenhuma mensagem ainda.\nDigite abaixo para testar.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _kMuted,
                                fontSize: 12,
                                height: 1.5,
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: _scrollCtrl,
                            padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
                            itemCount: _history.length,
                            itemBuilder: (_, index) {
                              return _SimulationChatBubble(
                                row: _history[index],
                              );
                            },
                          ),
                  ),
                ),
                if (_quickReplies.isNotEmpty)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                    child: Row(
                      children: [
                        for (final label in _quickReplies) ...[
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ActionChip(
                              label: Text(label, style: const TextStyle(fontSize: 11)),
                              backgroundColor: AppColors.surfaceElevated,
                              side: const BorderSide(color: AppColors.borderInteractive),
                              labelStyle: const TextStyle(color: AppColors.primary),
                              onPressed: _sending ? null : () => _send(label),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
                  color: const Color(0xFF1A2422),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _inputCtrl,
                          style: const TextStyle(color: _kText, fontSize: 13),
                          onSubmitted: (_) => _send(_inputCtrl.text),
                          decoration: InputDecoration(
                            hintText: 'Mensagem',
                            hintStyle: const TextStyle(color: _kSubtle, fontSize: 13),
                            filled: true,
                            fillColor: AppColors.surface,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(24),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: AppColors.primaryStrong,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _sending ? null : () => _send(_inputCtrl.text),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: _sending
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.onPrimary,
                                    ),
                                  )
                                : const Icon(
                                    Icons.send_rounded,
                                    size: 18,
                                    color: AppColors.onPrimary,
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMap() {
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: widget.draft.states.length,
      itemBuilder: (_, index) {
        final state = widget.draft.states[index];
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _kCard,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _kBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                state.name,
                style: const TextStyle(
                  color: _kText,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (state.message.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  state.message,
                  style: const TextStyle(color: _kMuted, fontSize: 12),
                ),
              ],
              if (state.transitions.isNotEmpty) ...[
                const SizedBox(height: 8),
                ...state.transitions
                    .where(
                      (t) =>
                          t.keywordCtrl.text.trim().isNotEmpty &&
                          t.targetState.isNotEmpty,
                    )
                    .map(
                      (t) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          children: [
                            const Text(
                              '\u2192 ',
                              style: TextStyle(color: _kSubtle),
                            ),
                            Expanded(
                              child: Text(
                                '"${t.keywordCtrl.text.trim()}" \u2192 ${t.targetState}',
                                style: const TextStyle(
                                  color: _kText,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

enum _FlowListAction { edit, test }

class _FlowListItem extends StatefulWidget {
  const _FlowListItem({
    required this.flow,
    required this.selected,
    required this.onSelect,
    required this.onEdit,
    required this.onTest,
  });

  final FlowSummaryModel flow;
  final bool selected;
  final VoidCallback onSelect;
  final Future<void> Function() onEdit;
  final Future<void> Function() onTest;

  @override
  State<_FlowListItem> createState() => _FlowListItemState();
}

class _FlowListItemState extends State<_FlowListItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final flow = widget.flow;
    final startState = (flow.startState ?? '').trim().isEmpty
        ? 'Nao definida'
        : flow.startState!.trim();

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onSelect,
            borderRadius: BorderRadius.circular(10),
            child: AnimatedContainer(
              duration: AppMotion.hoverOf(context),
              curve: AppMotion.hoverCurve,
              padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
              decoration: BoxDecoration(
                color: widget.selected
                    ? AppColors.primaryMuted
                    : (_hovered ? AppColors.surfaceSoft : Colors.transparent),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: widget.selected
                      ? _kAccent.withValues(alpha: 0.45)
                      : Colors.transparent,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          humanizeFlowName(flow.name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _kText,
                            fontSize: 13,
                            fontWeight: widget.selected
                                ? FontWeight.w700
                                : FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          (flow.description ?? '').trim().isEmpty
                              ? flow.name
                              : flow.description!.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: _kSubtle, fontSize: 11),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          startState == 'Nao definida'
                              ? 'Início não definido'
                              : 'Início: $startState',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: _kMuted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<_FlowListAction>(
                    tooltip: 'Ações da automação',
                    color: _kCard,
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      color: _kMuted,
                      size: 18,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: const BorderSide(color: _kBorder),
                    ),
                    onSelected: (action) async {
                      switch (action) {
                        case _FlowListAction.edit:
                          await widget.onEdit();
                          break;
                        case _FlowListAction.test:
                          await widget.onTest();
                          break;
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem<_FlowListAction>(
                        value: _FlowListAction.edit,
                        child: Text('Editar', style: TextStyle(color: _kText)),
                      ),
                      PopupMenuItem<_FlowListAction>(
                        value: _FlowListAction.test,
                        child: Text('Testar', style: TextStyle(color: _kText)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallBtn extends StatefulWidget {
  const _SmallBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_SmallBtn> createState() => _SmallBtnState();
}

class _SmallBtnState extends State<_SmallBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(6),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: _hovered ? const Color(0xFF2B3648) : _kCard,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: _kBorder),
            ),
            child: Icon(widget.icon, size: 15, color: _kMuted),
          ),
        ),
      ),
    );
  }
}

class _FlowEditorView extends StatefulWidget {
  const _FlowEditorView({
    super.key,
    required this.draft,
    required this.saving,
    required this.onSave,
    required this.autoOptionId,
    required this.onChanged,
    this.hasBaseSnapshot = false,
    this.isBaseVersion = true,
    this.restoring = false,
    this.isCreating = false,
    this.onRestoreBase,
    this.onTest,
    this.saveFeedback,
  });

  final _FlowDraft draft;
  final bool saving;
  final VoidCallback onSave;
  final String Function(String label, int index) autoOptionId;
  final VoidCallback onChanged;
  final bool hasBaseSnapshot;
  final bool isBaseVersion;
  final bool restoring;
  final bool isCreating;
  final VoidCallback? onRestoreBase;
  final VoidCallback? onTest;
  final String? saveFeedback;

  @override
  State<_FlowEditorView> createState() => _FlowEditorViewState();
}

class _FlowEditorViewState extends State<_FlowEditorView> {
  // Index of the node selected in the canvas; null = nothing selected
  int? _selectedIndex;
  // Whether the side panel is showing the quick-guide instead of a node config
  bool _showGuide = true;

  // Acoes disponiveis para o dropdown "Acoes" (carregadas em initState).
  List<FlowAction> _flowActions = const [];
  bool _loadingActions = false;

  @override
  void initState() {
    super.initState();
    _autoLayoutIfNeeded();
    _loadFlowActions();
    if (widget.draft.states.isNotEmpty) {
      _selectedIndex = 0;
      _showGuide = false;
    }
  }

  Future<void> _loadFlowActions() async {
    if (_loadingActions) return;
    setState(() => _loadingActions = true);
    try {
      final list = await actionsService.listActions();
      if (!mounted) return;
      setState(() {
        _flowActions = list;
      });
    } catch (_) {
      // Carregamento das acoes e best-effort. Em falha mantemos lista vazia
      // — o dropdown continua exibindo "Encaminhar para atendente" como default.
    } finally {
      if (mounted) {
        setState(() => _loadingActions = false);
      }
    }
  }

  // Give default positions to nodes that have none (Offset.zero)
  void _autoLayoutIfNeeded() {
    const double kNodeW = 220;
    const double kNodeH = 110;
    const double kColGap = 80;
    const double kRowGap = 40;
    const int kPerRow = 3;
    final states = widget.draft.states;
    for (var i = 0; i < states.length; i++) {
      if (states[i].position == Offset.zero) {
        final col = i % kPerRow;
        final row = i ~/ kPerRow;
        states[i].position = Offset(
          40.0 + col * (kNodeW + kColGap),
          40.0 + row * (kNodeH + kRowGap),
        );
      }
    }
  }

  void _addState({_NodeKind kind = _NodeKind.message}) {
    final isCond = kind == _NodeKind.condition;
    final newName = isCond
        ? (widget.draft.states.any((s) => s.isCondition)
            ? 'Condição ${widget.draft.states.where((s) => s.isCondition).length + 1}'
            : 'Horário de atendimento')
        : 'Etapa ${widget.draft.states.length + 1}';
    final int newIndex = widget.draft.states.length;
    Offset newPos = const Offset(40, 40);
    if (widget.draft.states.isNotEmpty) {
      final last = widget.draft.states.last;
      newPos = Offset(last.position.dx, last.position.dy + 150);
    }
    final draft = _StateDraft(
      name: newName,
      message: isCond ? 'Estamos no horário de atendimento?' : '',
      expanded: false,
      position: newPos,
      kind: kind,
    );
    if (isCond) {
      String pick(List<String> keys) {
        for (final k in keys) {
          final hit = widget.draft.states.where(
            (s) => !s.isCondition && s.name.toLowerCase().contains(k),
          );
          if (hit.isNotEmpty) return hit.first.name;
        }
        final others = widget.draft.states.where((s) => !s.isCondition);
        return others.isNotEmpty ? others.first.name : '';
      }

      final yes = pick(['horario', 'horário', 'funcionamento']);
      var no = pick(['cardapio', 'cardápio', 'promoc']);
      if (no.isEmpty || no == yes) {
        final alt = widget.draft.states
            .where((s) => !s.isCondition && s.name != yes)
            .map((s) => s.name);
        if (alt.isNotEmpty) no = alt.first;
      }
      draft.setYesNoTargets(yes: yes, no: no);
    }
    setState(() {
      widget.draft.states.add(draft);
      if (widget.draft.startState.isEmpty) {
        widget.draft.startState = newName;
      }
      _selectedIndex = newIndex;
      _showGuide = false;
    });
    widget.onChanged();
    if (isCond) {
      _forceAutoLayout();
    }
  }

  void _forceAutoLayout() {
    const double kNodeW = 220;
    const double kNodeH = 120;
    const double kColGap = 168;
    const double kRowGap = 84;
    final states = widget.draft.states;
    if (states.isEmpty) return;

    final startName = widget.draft.startState.isNotEmpty
        ? widget.draft.startState
        : states.first.name;
    final layers = <List<int>>[];
    final placed = <int>{};
    var frontier = <int>[];
    for (var i = 0; i < states.length; i++) {
      if (states[i].name == startName) frontier.add(i);
    }
    if (frontier.isEmpty) frontier = [0];

    while (frontier.isNotEmpty) {
      // Ordena: condições no meio; filhos SIM à esquerda, NÃO à direita.
      frontier.sort((a, b) {
        final sa = states[a];
        final sb = states[b];
        if (sa.isCondition != sb.isCondition) {
          return sa.isCondition ? 1 : -1;
        }
        return sa.name.compareTo(sb.name);
      });
      layers.add(List<int>.from(frontier));
      placed.addAll(frontier);
      final next = <int>[];
      for (final idx in frontier) {
        final s = states[idx];
        if (s.isCondition) {
          for (final target in [s.yesTarget, s.noTarget]) {
            if (target.isEmpty) continue;
            final j = states.indexWhere((x) => x.name == target);
            if (j >= 0 && !placed.contains(j) && !next.contains(j)) {
              next.add(j);
            }
          }
          continue;
        }
        final targets = <String>[
          ...s.options.map((o) => o.targetState),
          ...s.transitions.map((t) => t.targetState),
        ];
        for (final t in targets) {
          if (t.isEmpty) continue;
          final j = states.indexWhere((x) => x.name == t);
          if (j >= 0 && !placed.contains(j) && !next.contains(j)) next.add(j);
        }
      }
      // Preferência visual: SIM antes de NÃO quando ambos na mesma camada.
      next.sort((a, b) {
        final na = states[a].name;
        final nb = states[b].name;
        for (final idx in frontier) {
          final s = states[idx];
          if (!s.isCondition) continue;
          if (na == s.yesTarget && nb == s.noTarget) return -1;
          if (na == s.noTarget && nb == s.yesTarget) return 1;
        }
        return na.compareTo(nb);
      });
      frontier = next;
    }
    for (var i = 0; i < states.length; i++) {
      if (!placed.contains(i)) {
        layers.add([i]);
        placed.add(i);
      }
    }

    setState(() {
      for (var layer = 0; layer < layers.length; layer++) {
        final row = layers[layer];
        final totalW = row.length * kNodeW + (row.length - 1) * kColGap;
        final startX = 48.0;
        // Centraliza camadas estreitas sob o nó de origem.
        final offsetX = row.length == 1 ? startX + kColGap : startX;
        for (var col = 0; col < row.length; col++) {
          final idx = row[col];
          final s = states[idx];
          double x = offsetX + col * (kNodeW + kColGap);
          // Condição: centra; filhos SIM/NÃO abrem em leque na próxima camada.
          if (s.isCondition) {
            x = startX + (totalW > 0 ? (totalW - kNodeW) / 2 : 0);
          }
          states[idx].position = Offset(
            x,
            48.0 + layer * (kNodeH + kRowGap),
          );
        }
        // Ajuste final: para camada com exatamente 2 nós ligados a uma condição
        // da camada anterior, força SIM à esquerda e NÃO à direita.
        if (row.length == 2 && layer > 0) {
          for (final pIdx in layers[layer - 1]) {
            final p = states[pIdx];
            if (!p.isCondition) continue;
            final yes = states.indexWhere((x) => x.name == p.yesTarget);
            final no = states.indexWhere((x) => x.name == p.noTarget);
            if (yes >= 0 && no >= 0 && row.contains(yes) && row.contains(no)) {
              final mid = p.position.dx;
              states[yes].position = Offset(mid - (kNodeW + kColGap) / 2, states[yes].position.dy);
              states[no].position = Offset(mid + (kNodeW + kColGap) / 2, states[no].position.dy);
            }
          }
        }
      }
    });
    widget.onChanged();
  }

  /// Insere (ou reposiciona) condição de horário com destinos SIM/NÃO distintos.
  void _ensureHoursConditionDemo() {
    final draft = widget.draft;
    final states = draft.states;
    if (states.isEmpty) return;
    final existing = states.indexWhere(
      (s) =>
          s.isCondition &&
          s.message.toLowerCase().contains('horário'),
    );
    final start = draft.startState.isNotEmpty
        ? states.indexWhere((s) => s.name == draft.startState)
        : 0;
    final startIdx = start >= 0 ? start : 0;
    // Destinos: horário de funcionamento (SIM) e uma etapa de cardápio/fechado (NÃO).
    String pickTarget(List<String> prefer, {required String fallback}) {
      for (final p in prefer) {
        final hit = states.where(
          (s) => !s.isCondition && s.name.toLowerCase().contains(p),
        );
        if (hit.isNotEmpty) return hit.first.name;
      }
      final others = states.where((s) => !s.isCondition && s.name != states[startIdx].name);
      return others.isNotEmpty ? others.first.name : fallback;
    }

    final yesName = pickTarget(
      ['horario', 'horário', 'funcionamento'],
      fallback: states[startIdx].name,
    );
    final noName = pickTarget(
      ['cardapio', 'cardápio', 'promoc'],
      fallback: yesName,
    );
    // Garante destinos diferentes quando possível.
    final altNo = states
        .where((s) => !s.isCondition && s.name != yesName && s.name != states[startIdx].name)
        .map((s) => s.name)
        .toList();
    final resolvedNo = noName == yesName && altNo.isNotEmpty ? altNo.first : noName;

    if (existing >= 0) {
      states[existing].setYesNoTargets(yes: yesName, no: resolvedNo);
      states[existing].msgCtrl.text = 'Estamos no horário de atendimento?';
    } else {
      final cond = _StateDraft(
        name: 'Horário de atendimento',
        message: 'Estamos no horário de atendimento?',
        kind: _NodeKind.condition,
        position: Offset(
          states[startIdx].position.dx,
          states[startIdx].position.dy + 160,
        ),
      );
      cond.setYesNoTargets(yes: yesName, no: resolvedNo);
      // Liga o início à condição via transição.
      final startState = states[startIdx];
      final already = startState.transitions.any(
        (t) => t.targetState == cond.name,
      );
      if (!already) {
        startState.transitions.add(
          _TransitionDraft(keyword: 'horario', targetState: cond.name),
        );
      }
      states.add(cond);
    }
    _forceAutoLayout();
    setState(() {
      _selectedIndex = states.indexWhere((s) => s.isCondition);
      _showGuide = false;
    });
  }

  void _removeState(int index) {
    final removed = widget.draft.states[index];
    final removedName = removed.name;
    setState(() {
      widget.draft.states.removeAt(index);
      if (widget.draft.startState == removedName) {
        widget.draft.startState =
            widget.draft.states.isNotEmpty ? widget.draft.states.first.name : '';
      }
      if (_selectedIndex != null) {
        if (_selectedIndex == index) {
          _selectedIndex = null;
          _showGuide = true;
        } else if (_selectedIndex! > index) {
          _selectedIndex = _selectedIndex! - 1;
        }
      }
    });
    removed.dispose();
    widget.onChanged();
  }

  void _selectNode(int index) {
    setState(() {
      _selectedIndex = index;
      _showGuide = false;
    });
  }

  void _deselectNode() {
    if (_selectedIndex != null) {
      setState(() {
        _selectedIndex = null;
        _showGuide = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTopBar(draft),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 720;
              final canvas = draft.states.isEmpty
                  ? _buildEmptyCanvas()
                  : _FlowCanvas(
                      draft: draft,
                      selectedIndex: _selectedIndex,
                      onSelectNode: _selectNode,
                      onNodeMoved: (i, pos) {
                        setState(() => draft.states[i].position = pos);
                      },
                      onAddState: () => _addState(),
                      onAddCondition: () => _addState(kind: _NodeKind.condition),
                      onAutoLayout: () {
                        if (!draft.states.any((s) => s.isCondition)) {
                          _ensureHoursConditionDemo();
                        } else {
                          _forceAutoLayout();
                        }
                      },
                      onChanged: () {
                        setState(() {});
                        widget.onChanged();
                      },
                      onDeselectNode: _deselectNode,
                    );
              if (stacked) {
                return Column(
                  children: [
                    _buildCompactStepStrip(draft),
                    Expanded(
                      flex: 5,
                      child: draft.states.isEmpty
                          ? _buildEmptyCanvas()
                          : _FlowCanvas(
                              draft: draft,
                              selectedIndex: _selectedIndex,
                              onSelectNode: _selectNode,
                              onNodeMoved: (i, pos) {
                                setState(() => draft.states[i].position = pos);
                              },
                              onAddState: () => _addState(),
                              onAddCondition: () =>
                                  _addState(kind: _NodeKind.condition),
                              onAutoLayout: () {
                                if (!draft.states.any((s) => s.isCondition)) {
                                  _ensureHoursConditionDemo();
                                } else {
                                  _forceAutoLayout();
                                }
                              },
                              onChanged: () {
                                setState(() {});
                                widget.onChanged();
                              },
                              onDeselectNode: _deselectNode,
                              compact: true,
                            ),
                    ),
                    Expanded(
                      flex: 4,
                      child: Container(
                        decoration: const BoxDecoration(
                          color: _kSurface,
                          border: Border(top: BorderSide(color: _kBorder)),
                        ),
                        child: _buildSidePanel(draft),
                      ),
                    ),
                  ],
                );
              }
              final panelWidth = constraints.maxWidth < 980 ? 320.0 : 380.0;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: canvas),
                  Container(
                    width: panelWidth,
                    decoration: const BoxDecoration(
                      color: _kSurface,
                      border: Border(left: BorderSide(color: _kBorder)),
                    ),
                    child: _buildSidePanel(draft),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCompactStepStrip(_FlowDraft draft) {
    return SizedBox(
      height: 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        itemCount: draft.states.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          if (index == draft.states.length) {
            return ActionChip(
              avatar: const Icon(Icons.add_rounded, size: 16, color: _kOnAccent),
              label: const Text('Etapa'),
              backgroundColor: _kAccent,
              labelStyle: const TextStyle(color: _kOnAccent, fontSize: 12),
              onPressed: _addState,
            );
          }
          final selected = _selectedIndex == index;
          return ChoiceChip(
            label: Text(
              draft.states[index].name.isEmpty
                  ? 'Etapa ${index + 1}'
                  : draft.states[index].name,
            ),
            selected: selected,
            onSelected: (_) => _selectNode(index),
          );
        },
      ),
    );
  }

  Widget _buildSidePanel(_FlowDraft draft) {
    if (_showGuide || _selectedIndex == null || _selectedIndex! >= draft.states.length) {
      return _buildGuidePanel();
    }
    final index = _selectedIndex!;
    final state = draft.states[index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Panel header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            color: _kCard,
            border: Border(bottom: BorderSide(color: _kBorder)),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: _kAccent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _kBorder),
                ),
                alignment: Alignment.center,
                child: Text(
                  '${index + 1}',
                  style: const TextStyle(
                    color: _kAccentSoft,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  state.name.isEmpty ? 'Configurar etapa' : state.name,
                  style: const TextStyle(
                    color: _kText,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _SmallBtn(
                icon: Icons.delete_outline_rounded,
                tooltip: 'Excluir etapa',
                onTap: () => _removeState(index),
              ),
              const SizedBox(width: 4),
              _SmallBtn(
                icon: Icons.close_rounded,
                tooltip: 'Fechar painel',
                onTap: () => setState(() {
                  _selectedIndex = null;
                  _showGuide = true;
                }),
              ),
            ],
          ),
        ),
        // Panel body — scrollable config
        Expanded(
          child: _StateCard(
            state: state,
            stepNumber: index + 1,
            isStartState: draft.startState == state.name,
            stateNames: draft.stateNames,
            autoOptionId: widget.autoOptionId,
            onToggleExpanded: (_) {},
            onDelete: () => _removeState(index),
            onChanged: () {
              setState(() {});
              widget.onChanged();
            },
            flowActions: _flowActions,
            loadingActions: _loadingActions,
            sidePanelMode: true,
          ),
        ),
      ],
    );
  }

  Widget _buildGuidePanel() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.account_tree_rounded, color: _kAccentSoft, size: 20),
              SizedBox(width: 10),
              Text(
                'Editor visual de fluxo',
                style: TextStyle(
                  color: _kText,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Cada bloco no canvas representa uma etapa do seu fluxo de conversa. Clique em um bloco para configurar seu conte\u00fado e conex\u00f5es.',
            style: TextStyle(color: _kMuted, fontSize: 12, height: 1.5),
          ),
          const SizedBox(height: 20),
          _buildGuidePanelTip(
            icon: Icons.open_with_rounded,
            title: 'Arrastar blocos',
            desc: 'Segure e arraste qualquer bloco para reorganizar o layout do diagrama.',
          ),
          _buildGuidePanelTip(
            icon: Icons.arrow_forward_rounded,
            title: 'Conex\u00f5es autom\u00e1ticas',
            desc: 'As setas aparecem conforme voc\u00ea configura atalhos e regras de texto em cada etapa.',
          ),
          _buildGuidePanelTip(
            icon: Icons.touch_app_rounded,
            title: 'Configurar etapa',
            desc: 'Clique em qualquer bloco para abrir a configura\u00e7\u00e3o completa aqui neste painel lateral.',
          ),
          _buildGuidePanelTip(
            icon: Icons.add_box_outlined,
            title: 'Nova etapa',
            desc: 'Use o bot\u00e3o \u201cAdicionar etapa\u201d no canto inferior do canvas para inserir uma nova etapa.',
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _kAccent,
              foregroundColor: _kOnAccent,
              minimumSize: const Size.fromHeight(38),
            ),
            onPressed: _addState,
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('Adicionar etapa'),
          ),
        ],
      ),
    );
  }

  Widget _buildGuidePanelTip({
    required IconData icon,
    required String title,
    required String desc,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _kBorder),
            ),
            child: Icon(icon, color: _kAccentSoft, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: _kText, fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text(desc,
                    style: const TextStyle(
                        color: _kMuted, fontSize: 11, height: 1.45)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyCanvas() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.account_tree_outlined, size: 52, color: _kSubtle),
          const SizedBox(height: 16),
          const Text(
            'Nenhuma etapa criada ainda',
            style: TextStyle(color: _kMuted, fontSize: 14),
          ),
          const SizedBox(height: 6),
          const Text(
            'Crie a primeira etapa para come\u00e7ar a montar o fluxo visual.',
            style: TextStyle(color: _kSubtle, fontSize: 12),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _kAccent,
              foregroundColor: _kOnAccent,
            ),
            onPressed: _addState,
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('Criar primeira etapa'),
          ),
        ],
      ),
    );
  }

  Widget _buildVersionBar() {
    final hasBase = widget.hasBaseSnapshot;
    final isBase = widget.isBaseVersion;
    final canRestore = hasBase && !isBase && widget.onRestoreBase != null;

    // Quando ainda não existe um snapshot base (primeira edição), não mostramos
    // nenhum card de versão — o snapshot é criado automaticamente ao salvar.
    if (!hasBase) {
      return const SizedBox.shrink();
    }

    final Color badgeColor;
    final IconData badgeIcon;
    final String badgeLabel;
    final String badgeHint;
    if (isBase) {
      badgeColor = _kSuccess;
      badgeIcon = Icons.verified_outlined;
      badgeLabel = 'Versão base';
      badgeHint = 'Esta automação está igual à versão entregue pela plataforma.';
    } else {
      badgeColor = const Color(0xFFF59E0B);
      badgeIcon = Icons.edit_note_rounded;
      badgeLabel = 'Personalizada';
      badgeHint = 'Você fez ajustes — restaure para voltar à versão base sempre que quiser.';
    }

    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: badgeColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: badgeColor.withValues(alpha: 0.4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(badgeIcon, size: 14, color: badgeColor),
              const SizedBox(width: 6),
              Text(
                badgeLabel,
                style: TextStyle(
                  color: badgeColor,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Text(
            badgeHint,
            style: const TextStyle(color: _kSubtle, fontSize: 12, height: 1.4),
            overflow: TextOverflow.ellipsis,
            maxLines: 2,
          ),
        ),
        if (canRestore)
          TextButton.icon(
            onPressed: widget.restoring ? null : widget.onRestoreBase,
            icon: widget.restoring
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: _kAccentSoft),
                  )
                : const Icon(Icons.restore_rounded, size: 16, color: _kAccentSoft),
            label: Text(
              widget.restoring ? 'Restaurando...' : 'Restaurar para base',
              style: const TextStyle(
                color: _kAccentSoft,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildStartStateDropdown(_FlowDraft draft) {
    return Container(
      height: 36,
      constraints: const BoxConstraints(minWidth: 140),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _kBorder),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: draft.stateNames.contains(draft.startState)
              ? draft.startState
              : (draft.stateNames.isEmpty ? null : draft.stateNames.first),
          dropdownColor: _kCard,
          isDense: true,
          style: const TextStyle(color: _kText, fontSize: 13),
          hint: const Text(
            'Selecione',
            style: TextStyle(color: _kSubtle, fontSize: 13),
          ),
          items: draft.stateNames
              .map(
                (name) => DropdownMenuItem<String>(
                  value: name,
                  child: Text(name, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (value) {
            if (value == null) {
              return;
            }
            setState(() => draft.startState = value);
            widget.onChanged();
          },
        ),
      ),
    );
  }

  Widget _buildEditorActions() {
    final feedback = widget.saveFeedback;
    final feedbackColor = feedback == 'Salva' ? _kSuccess : _kDanger;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (feedback != null && feedback.isNotEmpty)
          Text(
            feedback,
            style: TextStyle(
              color: feedbackColor,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        if (widget.onTest != null)
          OutlinedButton.icon(
            onPressed: widget.onTest,
            icon: const Icon(Icons.play_arrow_rounded, size: 16),
            label: const Text('Testar'),
          ),
        PremiumAccentButton(
          label: widget.saving ? 'Salvando...' : 'Salvar',
          icon: widget.saving ? null : Icons.save_rounded,
          onPressed: widget.saving ? null : widget.onSave,
          dense: true,
        ),
      ],
    );
  }

  Widget _buildTopBar(_FlowDraft draft) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 720;
        return Container(
          padding: EdgeInsets.fromLTRB(
            compact ? 12 : 24,
            compact ? 10 : 14,
            compact ? 12 : 24,
            compact ? 10 : 14,
          ),
          decoration: const BoxDecoration(
            color: _kSurface,
            border: Border(bottom: BorderSide(color: _kBorder)),
            boxShadow: [
              BoxShadow(
                color: Color(0x12000000),
                blurRadius: 16,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (compact) ...[
                if (widget.isCreating) ...[
                  _LabeledField(
                    label: 'Nome da automa\u00e7\u00e3o',
                    child: _DarkField(
                      controller: draft.nameCtrl,
                      hint: 'Ex: Atendimento da loja',
                      onChanged: widget.onChanged,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                _LabeledField(
                  label: 'Descri\u00e7\u00e3o (opcional)',
                  child: _DarkField(
                    controller: draft.descCtrl,
                    hint: 'Descreva o objetivo desta automa\u00e7\u00e3o',
                    onChanged: widget.onChanged,
                  ),
                ),
                const SizedBox(height: 10),
                _LabeledField(
                  label: 'Primeira etapa',
                  child: _buildStartStateDropdown(draft),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: _buildEditorActions(),
                ),
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (widget.isCreating) ...[
                      SizedBox(
                        width: 220,
                        child: _LabeledField(
                          label: 'Nome da automa\u00e7\u00e3o',
                          child: _DarkField(
                            controller: draft.nameCtrl,
                            hint: 'Ex: Atendimento da loja',
                            onChanged: widget.onChanged,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                    ],
                    Expanded(
                      flex: 2,
                      child: _LabeledField(
                        label: 'Descri\u00e7\u00e3o (opcional)',
                        child: _DarkField(
                          controller: draft.descCtrl,
                          hint: 'Descreva o objetivo desta automa\u00e7\u00e3o',
                          onChanged: widget.onChanged,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    _LabeledField(
                      label: 'Primeira etapa',
                      child: SizedBox(
                        width: 176,
                        child: _buildStartStateDropdown(draft),
                      ),
                    ),
                    const SizedBox(width: 12),
                    _buildEditorActions(),
                  ],
                ),
              const SizedBox(height: 12),
              _buildVersionBar(),
            ],
          ),
        );
      },
    );
  }

}

// ═══════════════════════════════════════════════════════════════════════════
// CANVAS — visual block diagram editor
// ═══════════════════════════════════════════════════════════════════════════

class _FlowCanvas extends StatefulWidget {
  const _FlowCanvas({
    required this.draft,
    required this.selectedIndex,
    required this.onSelectNode,
    required this.onNodeMoved,
    required this.onAddState,
    required this.onChanged,
    this.onAddCondition,
    this.onAutoLayout,
    this.onDeselectNode,
    this.compact = false,
  });

  final _FlowDraft draft;
  final int? selectedIndex;
  final ValueChanged<int> onSelectNode;
  final void Function(int index, Offset position) onNodeMoved;
  final VoidCallback onAddState;
  final VoidCallback? onAddCondition;
  final VoidCallback? onAutoLayout;
  final VoidCallback onChanged;
  final VoidCallback? onDeselectNode;
  final bool compact;

  @override
  State<_FlowCanvas> createState() => _FlowCanvasState();
}

class _FlowCanvasState extends State<_FlowCanvas> {
  static const double kNodeW = 220.0;
  static const double kNodeH = 110.0;

  // Pan offset for the infinite canvas
  Offset _panOffset = Offset.zero;
  Offset? _panStart;
  Offset? _panStartOffset;
  double _zoom = 1.0;
  static const double _kZoomMin = 0.25;
  static const double _kZoomMax = 2.0;
  static const double _kZoomStep = 0.15;

  // Which node is being dragged
  int? _draggingIndex;

  void _onDragStart(int index) {
    setState(() => _draggingIndex = index);
    widget.onSelectNode(index);
  }

  // delta is in screen pixels; divide by zoom to get canvas units
  void _onDragDelta(Offset screenDelta) {
    if (_draggingIndex == null) return;
    final state = widget.draft.states[_draggingIndex!];
    widget.onNodeMoved(_draggingIndex!, state.position + screenDelta / _zoom);
  }

  void _onDragEnd() {
    setState(() => _draggingIndex = null);
  }

  void _zoomIn() => setState(() => _zoom = (_zoom + _kZoomStep).clamp(_kZoomMin, _kZoomMax));
  void _zoomOut() => setState(() => _zoom = (_zoom - _kZoomStep).clamp(_kZoomMin, _kZoomMax));
  void _zoomReset() => setState(() => _zoom = 1.0);

  void _fitToView(Size viewport) {
    final states = widget.draft.states;
    if (states.isEmpty || viewport.width <= 0 || viewport.height <= 0) return;
    double minX = states.first.position.dx;
    double minY = states.first.position.dy;
    double maxX = minX + kNodeW;
    double maxY = minY + kNodeH;
    for (final s in states) {
      minX = minX < s.position.dx ? minX : s.position.dx;
      minY = minY < s.position.dy ? minY : s.position.dy;
      maxX = maxX > s.position.dx + kNodeW ? maxX : s.position.dx + kNodeW;
      maxY = maxY > s.position.dy + kNodeH ? maxY : s.position.dy + kNodeH;
    }
    const pad = 48.0;
    final contentW = (maxX - minX) + pad * 2;
    final contentH = (maxY - minY) + pad * 2;
    final zx = viewport.width / contentW;
    final zy = viewport.height / contentH;
    final z = (zx < zy ? zx : zy).clamp(_kZoomMin, _kZoomMax);
    setState(() {
      _zoom = z;
      _panOffset = Offset(
        -minX + pad + (viewport.width / z - contentW) / 2,
        -minY + pad + (viewport.height / z - contentH) / 2,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewport = Size(constraints.maxWidth, constraints.maxHeight);
          return Listener(
        onPointerSignal: (event) {
          // Scroll wheel zoom
          if (event is PointerScrollEvent) {
            setState(() {
              final factor = event.scrollDelta.dy > 0 ? -_kZoomStep : _kZoomStep;
              _zoom = (_zoom + factor).clamp(_kZoomMin, _kZoomMax);
            });
          }
        },
        onPointerMove: (event) {
          if (event.buttons == 4) {
            // middle-mouse pan
            setState(() => _panOffset += event.delta / _zoom);
          }
        },
        child: GestureDetector(
          onTap: () => widget.onDeselectNode?.call(),
          onPanStart: (details) {
            if (_draggingIndex != null) return;
            _panStart = details.localPosition;
            _panStartOffset = _panOffset;
          },
          onPanUpdate: (details) {
            if (_draggingIndex != null) return;
            if (_panStart != null) {
              setState(() =>
                  _panOffset = _panStartOffset! + (details.localPosition - _panStart!) / _zoom);
            }
          },
          onPanEnd: (_) {
            _panStart = null;
            _panStartOffset = null;
          },
          child: Container(
            color: AppColors.background,
            child: Stack(
              children: [
                // Grid dots background
                Positioned.fill(child: CustomPaint(painter: _GridPainter(zoom: _zoom))),
                // Arrow painter (screen coordinates — zoom-aware)
                Positioned.fill(
                  child: CustomPaint(
                    painter: _FlowArrowPainter(
                      states: widget.draft.states,
                      panOffset: _panOffset,
                      zoom: _zoom,
                      nodeW: kNodeW,
                      nodeH: kNodeH,
                      selectedIndex: widget.selectedIndex,
                    ),
                  ),
                ),
                // Node blocks (screen coordinates — fixes drag boundary at zoom < 1)
                ...List.generate(widget.draft.states.length, (i) {
                  final state = widget.draft.states[i];
                  final screenPos = (state.position + _panOffset) * _zoom;
                  final isSelected = widget.selectedIndex == i;
                  final isStart = widget.draft.startState == state.name;
                  return Positioned(
                    left: screenPos.dx,
                    top: screenPos.dy,
                    child: Transform.scale(
                      scale: _zoom,
                      alignment: Alignment.topLeft,
                      child: SizedBox(
                        width: kNodeW,
                        child: _CanvasNode(
                          state: state,
                          stepNumber: i + 1,
                          isSelected: isSelected,
                          isStart: isStart,
                          isDragging: _draggingIndex == i,
                          onTap: () => widget.onSelectNode(i),
                          onDragStart: () => _onDragStart(i),
                          onDragDelta: _onDragDelta,
                          onDragEnd: _onDragEnd,
                        ),
                      ),
                    ),
                  );
                }),
                // Zoom controls (bottom-right)
                Positioned(
                  bottom: widget.compact ? 12 : 20,
                  right: widget.compact ? 12 : 20,
                  child: _buildZoomControls(viewport),
                ),
                // Add node button (bottom-left)
                Positioned(
                  bottom: widget.compact ? 12 : 20,
                  left: widget.compact ? 12 : 20,
                  child: _buildAddBtn(),
                ),
              ],
            ),
          ),
        ),
          );
        },
      ),
    );
  }

  Widget _buildZoomControls(Size viewport) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ZoomBtn(
            icon: Icons.fit_screen_rounded,
            tooltip: 'Enquadrar fluxo',
            onTap: () => _fitToView(viewport),
          ),
          _ZoomBtn(
            icon: Icons.remove_rounded,
            tooltip: 'Diminuir zoom',
            onTap: _zoomOut,
          ),
          InkWell(
            onTap: _zoomReset,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Text(
                '${(_zoom * 100).round()}%',
                style: const TextStyle(
                  color: _kMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          _ZoomBtn(
            icon: Icons.add_rounded,
            tooltip: 'Aumentar zoom',
            onTap: _zoomIn,
          ),
        ],
      ),
    );
  }

  Widget _buildAddBtn() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: _kAccent,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: widget.onAddState,
          icon: const Icon(Icons.add_rounded, size: 16),
          label: const Text('Etapa'),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFF4C975),
            side: const BorderSide(color: Color(0xFF8F794A)),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: widget.onAddCondition,
          icon: const Icon(Icons.call_split_rounded, size: 16),
          label: const Text('Condição'),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: _kMuted,
            side: const BorderSide(color: _kBorder),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: widget.onAutoLayout,
          icon: const Icon(Icons.account_tree_rounded, size: 16),
          label: const Text('Organizar'),
        ),
      ],
    );
  }
}

// ── Canvas node ────────────────────────────────────────────────────────────

class _CanvasNode extends StatefulWidget {
  const _CanvasNode({
    required this.state,
    required this.stepNumber,
    required this.isSelected,
    required this.isStart,
    required this.isDragging,
    required this.onTap,
    required this.onDragStart,
    required this.onDragDelta,
    required this.onDragEnd,
  });

  final _StateDraft state;
  final int stepNumber;
  final bool isSelected;
  final bool isStart;
  final bool isDragging;
  final VoidCallback onTap;
  final VoidCallback onDragStart;
  final ValueChanged<Offset> onDragDelta;
  final VoidCallback onDragEnd;

  @override
  State<_CanvasNode> createState() => _CanvasNodeState();
}

class _CanvasNodeState extends State<_CanvasNode> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final title = state.name.isEmpty ? 'Sem nome' : state.name;
    final msg = state.isCondition
        ? (state.message.isEmpty ? 'Condição SIM / NÃO' : state.message)
        : (state.message.isEmpty ? 'Sem mensagem' : state.message);
    final optCount = state.options.where((o) => o.labelCtrl.text.trim().isNotEmpty).length;
    final trCount = state.transitions.where((t) => t.keywordCtrl.text.trim().isNotEmpty).length;
    final isCond = state.isCondition;

    final borderColor = widget.isSelected
        ? (isCond ? const Color(0xFFF4C975) : _kAccentSoft)
        : (_hovered
            ? (isCond ? const Color(0xFF8F794A) : const Color(0xFF4B5563))
            : (isCond ? const Color(0xFF8F794A) : _kBorder));
    final bgColor = widget.isSelected
        ? (isCond ? const Color(0xFF2A2618) : const Color(0xFF1A2640))
        : (_hovered
            ? (isCond ? const Color(0xFF252218) : const Color(0xFF1F2D42))
            : (isCond ? const Color(0xFF1F1C14) : _kCard));

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.grab,
      child: GestureDetector(
        onTap: widget.onTap,
        onPanStart: (_) => widget.onDragStart(),
        onPanUpdate: (d) => widget.onDragDelta(d.delta),
        onPanEnd: (_) => widget.onDragEnd(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor, width: widget.isSelected ? 2 : 1),
            boxShadow: [
              BoxShadow(
                color: widget.isSelected
                    ? const Color(0x40F5A623)
                    : const Color(0x40000000),
                blurRadius: widget.isDragging ? 24 : 10,
                offset: Offset(0, widget.isDragging ? 10 : 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                decoration: BoxDecoration(
                  color: widget.isSelected
                      ? const Color(0x1FF5A623)
                      : const Color(0xFF111827),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: widget.isSelected
                            ? const Color(0x33F5A623)
                            : _kSurface,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: _kBorder),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${widget.stepNumber}',
                        style: TextStyle(
                          color: widget.isSelected ? _kAccentSoft : _kMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: widget.isSelected ? _kAccentSoft : _kText,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (widget.isStart)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF065F46),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'IN\u00cdCIO',
                          style: TextStyle(
                            color: _kSuccess,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Message preview
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Text(
                  _readableNodeText(msg),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _kMuted,
                    fontSize: 12,
                    height: 1.45,
                    fontFamilyFallback: <String>[
                      'Noto Color Emoji',
                      'Apple Color Emoji',
                      'Segoe UI Emoji',
                      'Noto Sans',
                    ],
                  ),
                ),
              ),
              // Footer chips
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                child: Wrap(
                  spacing: 6,
                  children: [
                    if (isCond) ...[
                      const _NodeChip(
                        icon: Icons.check_rounded,
                        label: 'SIM',
                        color: Color(0xFF10B981),
                      ),
                      const _NodeChip(
                        icon: Icons.close_rounded,
                        label: 'NÃO',
                        color: Color(0xFFF59E0B),
                      ),
                    ],
                    if (optCount > 0)
                      _NodeChip(
                        icon: Icons.shortcut_rounded,
                        label: '$optCount atalho${optCount != 1 ? "s" : ""}',
                        color: _kAccent,
                      ),
                    if (trCount > 0)
                      _NodeChip(
                        icon: Icons.alt_route_rounded,
                        label: '$trCount regra${trCount != 1 ? "s" : ""}',
                        color: const Color(0xFF10B981),
                      ),
                    if (state.requiresHandoff)
                      const _NodeChip(
                        icon: Icons.support_agent_rounded,
                        label: 'Handoff',
                        color: Color(0xFFF59E0B),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NodeChip extends StatelessWidget {
  const _NodeChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  color: color,
                  fontSize: 10,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

// ── Arrow painter ──────────────────────────────────────────────────────────

/// Remove � e corrige mojibake UTF-8→latin1 comum em emojis no canvas Web.
String _readableNodeText(String raw) {
  if (raw.isEmpty) return raw;
  var text = raw.replaceAll('\uFFFD', '');
  if (RegExp(r'[ÃÂð]').hasMatch(text)) {
    try {
      final fixed = utf8.decode(latin1.encode(text), allowMalformed: true);
      if (fixed.isNotEmpty) text = fixed;
    } catch (_) {}
  }
  return text;
}

class _FlowArrowPainter extends CustomPainter {
  _FlowArrowPainter({
    required this.states,
    required this.panOffset,
    required this.zoom,
    required this.nodeW,
    required this.nodeH,
    this.selectedIndex,
  });

  final List<_StateDraft> states;
  final Offset panOffset;
  final double zoom;
  final double nodeW;
  final double nodeH;
  final int? selectedIndex;

  @override
  void paint(Canvas canvas, Size size) {
    final String? selectedName = selectedIndex != null && selectedIndex! < states.length
        ? states[selectedIndex!].name
        : null;

    for (var srcIdx = 0; srcIdx < states.length; srcIdx++) {
      final src = states[srcIdx];
      final edges = <({String target, String? label, Color color})>[];
      if (src.isCondition) {
        final yes = src.yesTarget;
        final no = src.noTarget;
        if (yes.isNotEmpty) {
          edges.add((target: yes, label: 'SIM', color: AppColors.success));
        }
        if (no.isNotEmpty) {
          edges.add((target: no, label: 'NÃO', color: AppColors.warning));
        }
      } else {
        for (final o in src.options) {
          if (o.targetState.trim().isEmpty) continue;
          edges.add((
            target: o.targetState.trim(),
            label: o.labelCtrl.text.trim().isEmpty ? null : o.labelCtrl.text.trim(),
            color: AppColors.primaryHover,
          ));
        }
        for (final t in src.transitions) {
          if (t.targetState.trim().isEmpty) continue;
          edges.add((
            target: t.targetState.trim(),
            label: t.keywordCtrl.text.trim().isEmpty ? null : t.keywordCtrl.text.trim(),
            color: AppColors.primaryHover,
          ));
        }
      }

      for (final edge in edges) {
        final targetName = edge.target;
        final dstIndex = states.indexWhere(
          (s) =>
              s.name == targetName ||
              s.name.toLowerCase() == targetName.toLowerCase(),
        );
        if (dstIndex < 0) continue;
        final dst = states[dstIndex];

        // Destaca conexões do nó selecionado; suaviza as demais sem escondê-las.
        final related = selectedName == null ||
            src.name == selectedName ||
            dst.name == selectedName;
        final base = edge.color;
        final color = related ? base : base.withValues(alpha: 0.28);
        final stroke = related ? 3.2 : 1.5;

        final yBias = edge.label == 'SIM'
            ? -22.0 * zoom
            : (edge.label == 'NÃO' ? 22.0 * zoom : 0.0);
        final from = Offset(
          (src.position.dx + panOffset.dx + nodeW) * zoom,
          (src.position.dy + panOffset.dy + nodeH / 2) * zoom + yBias,
        );
        final to = Offset(
          (dst.position.dx + panOffset.dx) * zoom,
          (dst.position.dy + panOffset.dy + nodeH / 2) * zoom + yBias * 0.35,
        );

        final edgePaint = Paint()
          ..color = color
          ..strokeWidth = stroke
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round;
        final tipPaint = Paint()
          ..color = color
          ..style = PaintingStyle.fill;

        final dx = (to.dx - from.dx).abs().clamp(60.0 * zoom, 200.0 * zoom);
        final c1 = Offset(from.dx + dx * 0.6, from.dy);
        final c2 = Offset(to.dx - dx * 0.6, to.dy);

        final path = Path()
          ..moveTo(from.dx, from.dy)
          ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, to.dx, to.dy);
        canvas.drawPath(path, edgePaint);
        _drawArrowhead(canvas, tipPaint, to, c2);

        if (edge.label != null && edge.label!.isNotEmpty) {
          final mid = Offset(
            (from.dx + to.dx) / 2,
            (from.dy + to.dy) / 2 + yBias * 0.15,
          );
          final isBranch = edge.label == 'SIM' || edge.label == 'NÃO';
          final tp = TextPainter(
            text: TextSpan(
              text: edge.label,
              style: TextStyle(
                color: related || isBranch ? color : color.withValues(alpha: 0.85),
                fontSize: (related || isBranch ? 11 : 9) * zoom,
                fontWeight: FontWeight.w800,
                letterSpacing: isBranch ? 0.6 : 0,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          // Fundo discreto para o rótulo não sumir no grid.
          final bg = RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(mid.dx, mid.dy - tp.height / 2 - 1),
              width: tp.width + 8,
              height: tp.height + 4,
            ),
            const Radius.circular(4),
          );
          canvas.drawRRect(
            bg,
            Paint()..color = AppColors.background.withValues(alpha: 0.82),
          );
          tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - tp.height - 2));
        }
      }
    }
  }

  void _drawArrowhead(Canvas canvas, Paint paint, Offset tip, Offset controlPoint) {
    final raw = tip - controlPoint;
    final len = raw.distance;
    if (len == 0) return;
    final dir = raw / len;
    final size = 8.0 * zoom;
    final perp = Offset(-dir.dy, dir.dx);
    final left = tip - dir * size + perp * (size * 0.4);
    final right = tip - dir * size - perp * (size * 0.4);
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(left.dx, left.dy)
      ..lineTo(right.dx, right.dy)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _FlowArrowPainter old) => true;
}

// ── Grid background ────────────────────────────────────────────────────────

class _GridPainter extends CustomPainter {
  const _GridPainter({this.zoom = 1.0});
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFF1A2030);
    final step = (28.0 * zoom).clamp(8.0, 80.0);
    for (var x = step / 2; x < size.width; x += step) {
      for (var y = step / 2; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 1.2, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) => old.zoom != zoom;
}

class _ZoomBtn extends StatelessWidget {
  const _ZoomBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Icon(icon, size: 16, color: _kMuted),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// End of canvas
// ═══════════════════════════════════════════════════════════════════════════

class _StateCard extends StatefulWidget {
  const _StateCard({
    required this.state,
    required this.stepNumber,
    required this.isStartState,
    required this.stateNames,
    required this.autoOptionId,
    required this.onToggleExpanded,
    required this.onDelete,
    required this.onChanged,
    required this.flowActions,
    required this.loadingActions,
    this.sidePanelMode = false,
  });

  final _StateDraft state;
  final int stepNumber;
  final bool isStartState;
  final List<String> stateNames;
  final String Function(String label, int index) autoOptionId;
  final ValueChanged<bool> onToggleExpanded;
  final VoidCallback onDelete;
  final VoidCallback onChanged;
  final List<FlowAction> flowActions;
  final bool loadingActions;
  final bool sidePanelMode;

  @override
  State<_StateCard> createState() => _StateCardState();
}

class _StateCardState extends State<_StateCard> {
  bool _hovered = false;
  int _openSection = 0;

  // Atalhos foram removidos da UI; mantidos somente para compat YAML legada.
  // ignore: unused_element
  void _addOption() {
    final nextValue = 'opcao_${widget.state.options.length + 1}';
    setState(() => widget.state.options.add(_OptionDraft(value: nextValue)));
    widget.onChanged();
  }

  // ignore: unused_element
  void _removeOption(int index) {
    widget.state.options.removeAt(index).dispose();
    setState(() {});
    widget.onChanged();
  }

  void _addTransition() {
    setState(() => widget.state.transitions.add(_TransitionDraft()));
    widget.onChanged();
  }

  void _removeTransition(int index) {
    widget.state.transitions.removeAt(index).dispose();
    setState(() {});
    widget.onChanged();
  }

  int _filledOptionsCount(_StateDraft state) {
    return state.options
        .where((option) => option.labelCtrl.text.trim().isNotEmpty)
        .length;
  }

  int _filledTransitionsCount(_StateDraft state) {
    return state.transitions
        .where((transition) => transition.keywordCtrl.text.trim().isNotEmpty)
        .length;
  }

  Widget _buildStageSelect({
    required String? value,
    required ValueChanged<String?> onChanged,
  }) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: _kInput,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _kBorder),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          hint: const Text(
            'Selecionar etapa',
            style: TextStyle(color: _kSubtle, fontSize: 12),
          ),
          isExpanded: true,
          dropdownColor: _kCard,
          style: const TextStyle(color: _kText, fontSize: 12),
          items: widget.stateNames
              .map(
                (name) => DropdownMenuItem<String>(
                  value: name,
                  child: Text(name),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildEmptySectionState({
    Key? key,
    required IconData icon,
    required String message,
  }) {
    return Container(
      key: key,
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kInput,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: _kSubtle, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: _kSubtle,
                fontSize: 12,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBasicsSection(_StateDraft state) {
    return _EditorPanel(
      icon: Icons.chat_bubble_outline_rounded,
      title: '1. Mensagem desta etapa',
      description:
          'Defina o nome interno desta etapa e a mensagem principal que o cliente vai receber ao entrar nela.',
      child: _buildBasicsSectionBody(state),
    );
  }

  Widget _buildBasicsSectionBody(_StateDraft state) {
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _LabeledField(
            label: 'Nome da etapa',
            child: _DarkField(
              controller: state.nameCtrl,
              hint: 'Ex: Mensagem inicial',
              onChanged: () {
                setState(() {});
                widget.onChanged();
              },
            ),
          ),
          const SizedBox(height: 14),
          _LabeledField(
            label: 'Mensagem enviada ao usuario',
            child: TextField(
              controller: state.msgCtrl,
              onChanged: (_) {
                setState(() {});
                widget.onChanged();
              },
              maxLines: 4,
              minLines: 3,
              style: const TextStyle(color: _kText, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Ex: Ola! Como posso ajudar voce hoje?',
                hintStyle: const TextStyle(color: _kSubtle, fontSize: 13),
                filled: true,
                fillColor: _kInput,
                contentPadding: const EdgeInsets.all(12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: _kBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: _kBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: _kAccent),
                ),
              ),
            ),
          ),
        ],
    );
  }

  Widget _buildActionsSection(_StateDraft state) {
    return _EditorPanel(
      icon: Icons.settings_suggest_outlined,
      title: '4. A\u00e7\u00f5es',
      description:
          'Selecione a a\u00e7\u00e3o que esta etapa executa quando ativa.',
      child: _buildActionsSectionBody(state),
    );
  }

  /// Lista os itens disponiveis no dropdown de Acoes.
  /// Sempre incluiu o item virtual "Encaminhar para atendente" (chave handoff).
  List<_ActionOption> _availableActionOptions() {
    final options = <_ActionOption>[
      const _ActionOption(
        key: _kHandoffActionKey,
        label: 'Encaminhar para atendente',
        type: 'Padr\u00e3o do sistema',
        icon: Icons.support_agent_rounded,
      ),
    ];
    for (final action in widget.flowActions) {
      options.add(
        _ActionOption(
          key: action.name,
          label: action.name,
          type: action.actionType.label,
          icon: _iconForActionType(action.actionType),
        ),
      );
    }
    return options;
  }

  IconData _iconForActionType(ActionType type) {
    switch (type) {
      case ActionType.sendImage:
        return Icons.image_outlined;
      case ActionType.sendLink:
        return Icons.link_rounded;
      case ActionType.sendDocument:
        return Icons.description_outlined;
      case ActionType.httpRequest:
        return Icons.api_rounded;
      case ActionType.delay:
        return Icons.schedule_rounded;
    }
  }

  Widget _buildActionsSectionBody(_StateDraft state) {
    final options = _availableActionOptions();
    final knownKeys = options.map((o) => o.key).toSet();
    var currentKey = state.selectedActionKey.trim();
    if (currentKey.isEmpty || !knownKeys.contains(currentKey)) {
      // Caso a acao referenciada nao exista mais (ex: foi removida do tenant),
      // adicionamos como opcao temporaria para nao perder a referencia ao salvar.
      if (currentKey.isNotEmpty && currentKey != _kHandoffActionKey) {
        options.add(
          _ActionOption(
            key: currentKey,
            label: currentKey,
            type: 'A\u00e7\u00e3o desconhecida (n\u00e3o cadastrada)',
            icon: Icons.help_outline_rounded,
          ),
        );
      } else {
        currentKey = _kHandoffActionKey;
        state.selectedActionKey = _kHandoffActionKey;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _LabeledField(
          label: 'A\u00e7\u00e3o desta etapa',
          child: Container(
            decoration: BoxDecoration(
              color: _kInput,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _kBorder),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: currentKey,
                isExpanded: true,
                dropdownColor: _kCard,
                iconEnabledColor: _kMuted,
                style: const TextStyle(color: _kText, fontSize: 13),
                borderRadius: BorderRadius.circular(10),
                items: options
                    .map(
                      (option) => DropdownMenuItem<String>(
                        value: option.key,
                        child: Row(
                          children: [
                            Icon(option.icon, size: 16, color: _kAccentSoft),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    option.label,
                                    style: const TextStyle(
                                      color: _kText,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    option.type,
                                    style: const TextStyle(
                                      color: _kSubtle,
                                      fontSize: 11,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value == null) return;
                  setState(() {
                    state.selectedActionKey = value;
                    // Mantemos requiresHandoff/hookActionCtrl em sincronia para
                    // compatibilidade com partes do app que ainda leem esses
                    // campos diretamente (ex: badge "encaminha humano" no canvas).
                    state.requiresHandoff = value == _kHandoffActionKey;
                    state.hookActionCtrl.text =
                        value == _kHandoffActionKey ? '' : value;
                  });
                  widget.onChanged();
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (widget.loadingActions)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Carregando a\u00e7\u00f5es dispon\u00edveis...',
              style: TextStyle(color: _kSubtle, fontSize: 11),
            ),
          )
        else if (widget.flowActions.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Cadastre a\u00e7\u00f5es em "A\u00e7\u00f5es" para enriquecer esta lista (envio de imagem, link, integra\u00e7\u00e3o HTTP etc.).',
              style: TextStyle(color: _kSubtle, fontSize: 11, height: 1.4),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // In side-panel mode, always show expanded content in a scrollable list
    if (widget.sidePanelMode) {
      return _buildSidePanelContent(widget.state);
    }

    final state = widget.state;
    final title = state.nameCtrl.text.trim().isEmpty
        ? 'Nome da etapa'
        : state.nameCtrl.text.trim();
    final previewText = state.msgCtrl.text.trim().isEmpty
        ? 'Defina a mensagem principal desta etapa para orientar o cliente.'
        : state.msgCtrl.text.trim();
    final buttonsCount = _filledOptionsCount(state);
    final transitionsCount = _filledTransitionsCount(state);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: state.expanded ? _kAccentSoft : _kBorder,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0x40000000),
              blurRadius: _hovered ? 14 : 10,
              offset: Offset(0, _hovered ? 6 : 4),
            ),
          ],
        ),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: () => widget.onToggleExpanded(!state.expanded),
                borderRadius: BorderRadius.vertical(
                  top: const Radius.circular(11),
                  bottom:
                      state.expanded ? Radius.zero : const Radius.circular(11),
                ),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(20, 16, 14, 16),
                  decoration: BoxDecoration(
                    color: state.expanded ? const Color(0xFF243044) : _kCard,
                    borderRadius: BorderRadius.vertical(
                      top: const Radius.circular(11),
                      bottom: state.expanded
                          ? Radius.zero
                          : const Radius.circular(11),
                    ),
                    border: state.expanded
                        ? const Border(bottom: BorderSide(color: _kBorder))
                        : null,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: state.expanded
                              ? const Color(0x1FF5A623)
                              : _kSurface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _kBorder),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${widget.stepNumber}',
                          style: const TextStyle(
                            color: _kText,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: _kText,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (widget.isStartState) ...[
                                  const SizedBox(width: 10),
                                  const _StateSummaryChip(
                                    icon: Icons.play_arrow_rounded,
                                    label: 'Etapa inicial',
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              previewText,
                              maxLines: state.expanded ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _kMuted,
                                fontSize: 12,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _StateSummaryChip(
                                  icon: Icons.list_alt_rounded,
                                  label: '$buttonsCount atalhos',
                                ),
                                _StateSummaryChip(
                                  icon: Icons.keyboard_rounded,
                                  label: '$transitionsCount regras de texto',
                                ),
                                if (state.requiresHandoff)
                                  const _StateSummaryChip(
                                    icon: Icons.support_agent_rounded,
                                    label: 'Encaminha para humano',
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        children: [
                          Icon(
                            state.expanded
                                ? Icons.keyboard_arrow_down_rounded
                                : Icons.chevron_right_rounded,
                            color: _kMuted,
                            size: 20,
                          ),
                          const SizedBox(height: 8),
                          Tooltip(
                            message: 'Remover esta etapa',
                            child: InkWell(
                              onTap: widget.onDelete,
                              borderRadius: BorderRadius.circular(6),
                              child: const Padding(
                                padding: EdgeInsets.all(6),
                                child: Icon(
                                  Icons.delete_outline_rounded,
                                  size: 16,
                                  color: _kDanger,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (state.expanded)
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildBasicsSection(state),
                      const SizedBox(height: 16),
                      _buildTransitionsSection(state),
                      const SizedBox(height: 16),
                      _buildActionsSection(state),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // Os atalhos de resposta foram removidos da UI (substituidos por "Regras de
  // texto" e o dropdown de "A\u00e7\u00f5es"). Mantemos o body abaixo apenas como
  // referencia historica (nao chamado de lugar nenhum) para nao quebrar
  // fluxos antigos no YAML — `_OptionDraft` continua sendo serializado.
  // ignore: unused_element
  Widget _buildOptionsSectionBody(_StateDraft state) {
    return AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (child, animation) {
          final offset = Tween<Offset>(
            begin: const Offset(0, 0.08),
            end: Offset.zero,
          ).animate(animation);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(position: offset, child: child),
          );
        },
        child: state.options.isEmpty
            ? _buildEmptySectionState(
                key: const ValueKey('options-empty'),
                icon: Icons.touch_app_outlined,
                message:
                    'Nenhum atalho configurado. Deixe vazio para conversa 100% livre por texto.',
              )
            : Column(
                key: const ValueKey('options-list'),
                children: List.generate(state.options.length, (index) {
                  final option = state.options[index];
                  return Container(
                    margin: EdgeInsets.only(
                      bottom: index == state.options.length - 1 ? 0 : 12,
                    ),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _kInput,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _kBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _StateSummaryChip(
                              icon: Icons.touch_app_outlined,
                              label: 'Atalho ${index + 1}',
                            ),
                            const Spacer(),
                            Tooltip(
                              message: 'Remover atalho',
                              child: InkWell(
                                onTap: () => _removeOption(index),
                                borderRadius: BorderRadius.circular(6),
                                child: const Padding(
                                  padding: EdgeInsets.all(6),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 15,
                                    color: _kSubtle,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final stacked = constraints.maxWidth < 620;
                            final textField = Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'O que o cliente pode dizer',
                                  style: TextStyle(
                                    color: _kSubtle,
                                    fontSize: 11,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                _DarkField(
                                  controller: option.labelCtrl,
                                  hint: 'Ex: Prazo de entrega',
                                  onChanged: () {
                                    setState(() {});
                                    widget.onChanged();
                                  },
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Identificador automatico: ${widget.autoOptionId(option.labelCtrl.text.trim(), index)}',
                                  style: const TextStyle(
                                    color: _kSubtle,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            );
                            final targetField = Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Para qual etapa ele leva?',
                                  style: TextStyle(
                                    color: _kSubtle,
                                    fontSize: 11,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                _buildStageSelect(
                                  value: widget.stateNames.contains(option.targetState)
                                      ? option.targetState
                                      : null,
                                  onChanged: (value) {
                                    if (value == null) {
                                      return;
                                    }
                                    setState(() => option.targetState = value);
                                    widget.onChanged();
                                  },
                                ),
                              ],
                            );

                            if (stacked) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  textField,
                                  const SizedBox(height: 12),
                                  targetField,
                                ],
                              );
                            }

                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(flex: 2, child: textField),
                                const SizedBox(width: 12),
                                Expanded(child: targetField),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  );
                }),
              ),
    );
  }

  Widget _buildTransitionsSection(_StateDraft state) {
    return _EditorPanel(
      icon: Icons.keyboard_rounded,
      title: '3. Regras para texto digitado',
      description:
          'Use quando o cliente pode escrever livremente. Cada regra envia a conversa para outra etapa.',
      action: _DashedActionButton(
        icon: Icons.add_rounded,
        label: 'Adicionar regra',
        onTap: _addTransition,
      ),
      child: _buildTransitionsSectionBody(state),
    );
  }

  Widget _buildTransitionsSectionBody(_StateDraft state) {
    return state.transitions.isEmpty
          ? _buildEmptySectionState(
              icon: Icons.keyboard_rounded,
              message:
                  'Nenhuma regra de texto configurada. Pode deixar vazio se este passo usar somente atalhos.',
            )
          : Column(
              children: List.generate(state.transitions.length, (index) {
                final transition = state.transitions[index];
                return Container(
                  margin: EdgeInsets.only(
                    bottom: index == state.transitions.length - 1 ? 0 : 12,
                  ),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _kInput,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _kBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _StateSummaryChip(
                            icon: Icons.subdirectory_arrow_right_rounded,
                            label: 'Regra ${index + 1}',
                          ),
                          const Spacer(),
                          Tooltip(
                            message: 'Remover regra',
                            child: InkWell(
                              onTap: () => _removeTransition(index),
                              borderRadius: BorderRadius.circular(6),
                              child: const Padding(
                                padding: EdgeInsets.all(6),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 15,
                                  color: _kSubtle,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final stacked = constraints.maxWidth < 620;
                          final keywordField = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Quando o cliente escrever',
                                style: TextStyle(
                                  color: _kSubtle,
                                  fontSize: 11,
                                ),
                              ),
                              const SizedBox(height: 4),
                              TextField(
                                controller: transition.keywordCtrl,
                                onChanged: (_) {
                                  setState(() {});
                                  widget.onChanged();
                                },
                                style: const TextStyle(
                                  color: _kText,
                                  fontSize: 13,
                                ),
                                decoration: InputDecoration(
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 9,
                                  ),
                                  hintText: 'Ex: entrega',
                                  hintStyle: const TextStyle(
                                    color: _kSubtle,
                                    fontSize: 13,
                                  ),
                                  filled: true,
                                  fillColor: _kSurface,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide: const BorderSide(color: _kBorder),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide: const BorderSide(color: _kBorder),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide: const BorderSide(color: _kAccent),
                                  ),
                                ),
                              ),
                            ],
                          );
                          final targetField = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Para qual etapa deve ir?',
                                style: TextStyle(
                                  color: _kSubtle,
                                  fontSize: 11,
                                ),
                              ),
                              const SizedBox(height: 4),
                              _buildStageSelect(
                                value:
                                    widget.stateNames.contains(transition.targetState)
                                        ? transition.targetState
                                        : null,
                                onChanged: (value) {
                                  if (value == null) {
                                    return;
                                  }
                                  setState(() => transition.targetState = value);
                                  widget.onChanged();
                                },
                              ),
                            ],
                          );

                          if (stacked) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                keywordField,
                                const SizedBox(height: 12),
                                targetField,
                              ],
                            );
                          }

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: keywordField),
                              const SizedBox(width: 12),
                              Expanded(child: targetField),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                );
              }),
    );
  }

  Widget _buildAccordionSection({
    required int index,
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget child,
    Widget? headerAction,
  }) {
    final isOpen = _openSection == index;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isOpen ? _kCard : _kSubCard.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isOpen ? _kAccent.withValues(alpha: 0.45) : _kBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => setState(() => _openSection = index),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: isOpen
                            ? _kAccent.withValues(alpha: 0.18)
                            : _kSurface,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${index + 1}',
                        style: TextStyle(
                          color: isOpen ? _kAccentSoft : _kMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              color: isOpen ? _kText : _kMuted,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (!isOpen) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _kSubtle,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (headerAction != null && isOpen) ...[
                      headerAction,
                      const SizedBox(width: 6),
                    ],
                    Icon(
                      isOpen
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: _kMuted,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (isOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: child,
            ),
        ],
      ),
    );
  }

  Widget _buildConditionBranches(_StateDraft state) {
    final names = widget.stateNames.where((n) => n != state.name).toList();
    String? pick(String current) =>
        names.contains(current) ? current : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Caminhos independentes da condição. A resposta do cliente decide o próximo bloco.',
          style: TextStyle(color: _kMuted, fontSize: 12, height: 1.4),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.successSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.success.withValues(alpha: 0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('SIM',
                  style: TextStyle(
                      color: AppColors.success,
                      fontSize: 11,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              _buildStageSelect(
                value: pick(state.yesTarget),
                onChanged: (v) {
                  state.setYesNoTargets(yes: v ?? '', no: state.noTarget);
                  setState(() {});
                  widget.onChanged();
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.warningSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.warning.withValues(alpha: 0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('NÃO',
                  style: TextStyle(
                      color: AppColors.warning,
                      fontSize: 11,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              _buildStageSelect(
                value: pick(state.noTarget),
                onChanged: (v) {
                  state.setYesNoTargets(yes: state.yesTarget, no: v ?? '');
                  setState(() {});
                  widget.onChanged();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSidePanelContent(_StateDraft state) {
    if (state.isCondition) {
      return ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _buildAccordionSection(
            index: 0,
            icon: Icons.call_split_rounded,
            title: 'Condição',
            subtitle: 'Pergunta e caminhos SIM / NÃO',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _LabeledField(
                  label: 'Nome do bloco',
                  child: _DarkField(
                    controller: state.nameCtrl,
                    hint: 'Ex: Horário de atendimento',
                    onChanged: () {
                      setState(() {});
                      widget.onChanged();
                    },
                  ),
                ),
                const SizedBox(height: 12),
                _LabeledField(
                  label: 'Pergunta ao cliente',
                  child: TextField(
                    controller: state.msgCtrl,
                    onChanged: (_) {
                      setState(() {});
                      widget.onChanged();
                    },
                    maxLines: 3,
                    minLines: 2,
                    style: const TextStyle(color: _kText, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Ex: Estamos no horário de atendimento?',
                      hintStyle: const TextStyle(color: _kSubtle, fontSize: 12),
                      filled: true,
                      fillColor: _kInput,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: _kBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: _kBorder),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _buildConditionBranches(state),
              ],
            ),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _buildAccordionSection(
          index: 0,
          icon: Icons.chat_bubble_outline_rounded,
          title: 'Mensagem desta etapa',
          subtitle: 'Texto que o cliente recebe',
          child: _buildBasicsSectionBody(state),
        ),
        _buildAccordionSection(
          index: 1,
          icon: Icons.keyboard_rounded,
          title: 'Regras de texto',
          subtitle: 'Quando o cliente escreve livremente',
          headerAction: _DashedActionButton(
            icon: Icons.add_rounded,
            label: 'Regra',
            onTap: _addTransition,
          ),
          child: _buildTransitionsSectionBody(state),
        ),
        _buildAccordionSection(
          index: 2,
          icon: Icons.bolt_rounded,
          title: 'A\u00e7\u00f5es',
          subtitle: 'O que esta etapa executa',
          child: _buildActionsSectionBody(state),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _DashedActionButton extends StatelessWidget {
  const _DashedActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: CustomPaint(
          painter: const _DashedRoundedPainter(color: _kAccentSoft),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: _kAccentSoft),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: const TextStyle(
                    color: _kAccentSoft,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedRoundedPainter extends CustomPainter {
  const _DashedRoundedPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)),
      );

    const dash = 6.0;
    const gap = 4.0;

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = (distance + dash).clamp(0.0, metric.length).toDouble();
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _StateSummaryChip extends StatelessWidget {
  const _StateSummaryChip({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: _kSurface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: _kMuted),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: _kMuted,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _EditorPanel extends StatelessWidget {
  const _EditorPanel({
    required this.icon,
    required this.title,
    required this.description,
    required this.child,
    this.action,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            _kCard,
            _kSubCard.withValues(alpha: 0.85),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0x1FF5A623),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: _kAccentSoft, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: _kText,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: const TextStyle(
                        color: _kMuted,
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              if (action != null) ...[
                const SizedBox(width: 12),
                action!,
              ],
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(color: _kSubtle, fontSize: 11)),
        const SizedBox(height: 4),
        child,
      ],
    );
  }
}

class _DarkField extends StatelessWidget {
  const _DarkField({
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: TextField(
        controller: controller,
        onChanged: (_) => onChanged(),
        style: const TextStyle(color: _kText, fontSize: 13),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          hintText: hint,
          hintStyle: const TextStyle(color: _kSubtle, fontSize: 13),
          filled: true,
          fillColor: _kSubCard,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _kBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _kBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _kAccent),
          ),
        ),
      ),
    );

  }

}

class _RestoreBaseDialog extends StatefulWidget {
  const _RestoreBaseDialog({required this.flowName});

  final String flowName;

  @override
  State<_RestoreBaseDialog> createState() => _RestoreBaseDialogState();
}

class _RestoreBaseDialogState extends State<_RestoreBaseDialog> {
  late final String _expectedConfirmation;
  final TextEditingController _confirmCtrl = TextEditingController();
  bool _matches = false;

  @override
  void initState() {
    super.initState();
    _expectedConfirmation =
        'RESTAURAR ${humanizeFlowName(widget.flowName).toUpperCase()}';
    _confirmCtrl.addListener(_onChanged);
  }

  void _onChanged() {
    final value = _confirmCtrl.text.trim();
    final matches = value == _expectedConfirmation;
    if (matches != _matches) {
      setState(() => _matches = matches);
    }
  }

  @override
  void dispose() {
    _confirmCtrl.removeListener(_onChanged);
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: _kSurface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _kBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _kAccentSoft.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.restore_rounded, color: _kAccentSoft),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Restaurar para a versão base',
                      style: TextStyle(
                        color: _kText,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'Esta ação substitui a automação atual de "${humanizeFlowName(widget.flowName)}" pela versão original entregue pela plataforma. '
                'Todos os seus ajustes serão sobrescritos. Esta operação não pode ser desfeita automaticamente.',
                style: const TextStyle(color: _kMuted, fontSize: 13, height: 1.55),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF1F1308),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF92400E)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Icon(Icons.warning_amber_rounded, color: Color(0xFFFCD34D), size: 18),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Recomendamos salvar manualmente antes (ou copiar o YAML) caso queira preservar os ajustes atuais.',
                        style: TextStyle(
                          color: Color(0xFFFDE68A),
                          fontSize: 12.5,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Para confirmar, digite exatamente:',
                style: const TextStyle(color: _kSubtle, fontSize: 12),
              ),
              const SizedBox(height: 6),
              SelectableText(
                _expectedConfirmation,
                style: const TextStyle(
                  color: _kAccentSoft,
                  fontFamily: 'monospace',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _confirmCtrl,
                style: const TextStyle(color: _kText, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Digite o texto acima para liberar a ação',
                  hintStyle: const TextStyle(color: _kSubtle, fontSize: 12.5),
                  filled: true,
                  fillColor: const Color(0xFF0F1421),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: _kBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: _kBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(
                      color: _matches ? _kSuccess : _kAccent,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text(
                      'Cancelar',
                      style: TextStyle(color: _kMuted),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _matches ? _kAccentSoft : _kBorder,
                      foregroundColor: _matches ? Colors.white : _kSubtle,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    ),
                    onPressed: _matches
                        ? () => Navigator.of(context).pop(true)
                        : null,
                    icon: const Icon(Icons.restore_rounded, size: 16),
                    label: const Text('Restaurar base agora'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AutomationsInlineError extends StatelessWidget {
  const _AutomationsInlineError({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, color: _kDanger, size: 28),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _kText, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AutomationsSkeleton extends StatelessWidget {
  const _AutomationsSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: 5,
      itemBuilder: (_, __) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Container(
          height: 56,
          decoration: BoxDecoration(
            color: AppColors.surfaceSoft,
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }
}
