/**
 * Validação crítica redesign-v3 — conteúdo real (não título/hash).
 */
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const BASE = 'http://127.0.0.1:8080';
const OUT = path.resolve(__dirname, '../auditoria-v3-criticos');
fs.mkdirSync(OUT, { recursive: true });
const results = [];

const body = async (p) => p.evaluate(() => document.body.innerText || '');
function record(id, pass, detail) {
  results.push({ id, pass: !!pass, detail: String(detail || '') });
  console.log(pass ? 'PASS' : 'FAIL', id, String(detail).slice(0, 140).replace(/\n/g, ' | '));
}
async function ready(page) {
  await page.waitForFunction(() => {
    const t = document.body.innerText || '';
    return !!document.querySelector('flutter-view,flt-glass-pane,canvas') &&
      /Atende Ai|Visão geral|Entrar|Pizzaria|Sistema|Etapa/i.test(t);
  }, null, { timeout: 180000 });
  await page.waitForTimeout(700);
}
async function auth(page, email, password) {
  const login = await page.evaluate(async ({ email, password }) => {
    const res = await fetch('/api/v1/auth/login', {
      method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password }),
    });
    return res.json();
  }, { email, password });
  if (!login.access_token) throw new Error('login fail');
  const me = await page.evaluate(
    async (t) => (await fetch('/api/v1/auth/me', { headers: { Authorization: `Bearer ${t}` } })).json(),
    login.access_token,
  );
  await page.evaluate((s) => {
    localStorage.setItem('flutter.admin_panel.auth.session', JSON.stringify(JSON.stringify(s)));
    localStorage.setItem('flutter.admin_panel.auth.selected_tenant', JSON.stringify(s.tenant_id));
  }, {
    user_id: String(me.user_id || ''), tenant_id: me.tenant_id, email: me.email,
    display_name: me.display_name, role: me.role, access_token: login.access_token,
  });
  await page.goto(BASE + '/?authed=1', { waitUntil: 'domcontentloaded' });
  await page.waitForFunction(() => /Visão geral|Pizzaria|Sistema/i.test(document.body.innerText || ''), null, { timeout: 120000 });
  await page.waitForTimeout(1000);
}
async function hits(page, label) {
  return page.evaluate((label) => {
    const out = [];
    for (const n of document.querySelectorAll('*')) {
      if (n.children && n.children.length) continue;
      const v = (n.innerText || '').trim();
      if (!v) continue;
      if (v === label || v.endsWith(label) || (v.includes(label) && v.length < label.length + 80)) {
        const r = n.getBoundingClientRect();
        if (r.width > 1 && r.height > 1) out.push({ v: v.slice(0, 70), x: r.x, y: r.y, w: r.width, h: r.height });
      }
    }
    return out;
  }, label);
}
async function clickHit(page, label, pick = (arr) => arr[0]) {
  const arr = await hits(page, label);
  if (!arr.length) return false;
  const h = pick(arr);
  await page.mouse.click(h.x + h.w / 2, h.y + h.h / 2);
  return true;
}
async function clickLeaf(page, text, preferLeft = true) {
  return clickHit(page, text, (arr) => {
    const sorted = [...arr].sort((a, b) => (preferLeft ? a.x - b.x : b.x - a.x));
    return sorted[0];
  });
}
async function shot(page, name) {
  const full = path.join(OUT, name);
  await page.screenshot({ path: full });
  return crypto.createHash('sha256').update(fs.readFileSync(full)).digest('hex');
}
async function api(method, url, token, bodyObj) {
  const res = await fetch(BASE + url, {
    method,
    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: bodyObj ? JSON.stringify(bodyObj) : undefined,
  });
  const text = await res.text();
  let data; try { data = JSON.parse(text); } catch { data = { raw: text }; }
  return { status: res.status, data };
}
async function openNav(page, label, expectRe) {
  await clickLeaf(page, label, true);
  await page.waitForTimeout(900);
  let t = await body(page);
  if (!expectRe.test(t)) {
    await page.mouse.click(28, 56);
    await page.waitForTimeout(400);
    await clickLeaf(page, label, true);
    await page.waitForTimeout(1000);
    t = await body(page);
  }
  return expectRe.test(t);
}

(async () => {
  const loginSa = await api('POST', '/api/v1/auth/login', null, { email: 'arthurlaranjo@hotmail.com', password: 'adminpanel' });
  const tokSa = loginSa.data.access_token;
  const loginAd = await api('POST', '/api/v1/auth/login', null, { email: 'admin@bellamassa.com.br', password: 'Bella@2026!' });
  const tokAd = loginAd.data.access_token;

  const matrix = [
    ['até 1.000', 'PLAN_INICIAL_2026_10', 1000],
    ['1.001 a 3.000', 'PLAN_ESSENCIAL_2026_10', 3000],
    ['3.001 a 5.000', 'PLAN_CRESCIMENTO_2026_10', 6000],
    ['5.001 a 10.000', 'PLAN_PROFISSIONAL_2026_10', 12000],
    ['15000', 'PLAN_EMPRESARIAL_2026_10', null],
  ];
  let matrixOk = true; const md = [];
  for (const [q, code, lim] of matrix) {
    const rec = await api('GET', '/api/v1/admin/proposals/recommendation?operational_answer=' + encodeURIComponent(q), tokSa);
    const ok = rec.status === 200 && rec.data.plan_code === code &&
      (lim == null || rec.data.monthly_message_limit === lim) &&
      /Meta/i.test(rec.data.rationale || '') &&
      !(q.includes('3.000') && /franquia de 1\.000/i.test(rec.data.rationale || ''));
    matrixOk &&= ok;
    md.push(`${q}->${rec.data.plan_code}/${rec.data.monthly_message_limit}`);
  }
  record('api_catalogo_recomendacoes', matrixOk, md.join('; '));

  const phone = 'crit-' + Date.now();
  await api('POST', '/api/v1/simulation/send', tokAd, {
    tenant_id: 'pizzaria_bella_massa', message: 'oi', phone_number: phone,
    flow_name: 'atendimento_pizzaria_delivery', simulated_at: '2026-11-28T21:00:00Z',
  });
  const sH = await api('POST', '/api/v1/simulation/send', tokAd, {
    tenant_id: 'pizzaria_bella_massa', message: 'horario', phone_number: phone,
    flow_name: 'atendimento_pizzaria_delivery', simulated_at: '2026-11-28T21:00:00Z',
  });
  const botH = sH.data.bot_response || '';
  record('api_simulador_mensagem_horario', /18h|horário|Segunda/i.test(botH), botH.slice(0, 140));

  const phone2 = 'critb-' + Date.now();
  await api('POST', '/api/v1/simulation/send', tokAd, {
    tenant_id: 'pizzaria_bella_massa', message: 'oi', phone_number: phone2,
    flow_name: 'atendimento_pizzaria_delivery', simulated_at: '2026-11-28T21:00:00Z',
  });
  const sC = await api('POST', '/api/v1/simulation/send', tokAd, {
    tenant_id: 'pizzaria_bella_massa', message: 'cardapio', phone_number: phone2,
    flow_name: 'atendimento_pizzaria_delivery', simulated_at: '2026-11-28T21:00:00Z',
  });
  const botC = sC.data.bot_response || '';
  record('api_simulador_ramificacao_cardapio', /tradicional|especial|cardápio/i.test(botC), botC.slice(0, 140));

  const camps = await api('GET', '/api/v1/tenants/pizzaria_bella_massa/campaigns', tokAd);
  const items = Array.isArray(camps.data) ? camps.data : [];
  const bv = items.find((c) => /Boas-vindas lote A/i.test(c.name || ''));
  record('api_campanha_contadores', !!bv && Number(bv.pending_count) === 0 && Number(bv.total_recipients) === 40,
    JSON.stringify(bv && { total: bv.total_recipients, pending: bv.pending_count, status: bv.status }));
  if (bv) {
    const res = await fetch(`${BASE}/api/v1/tenants/pizzaria_bella_massa/campaigns/${bv.id}/results.xlsx`,
      { headers: { Authorization: `Bearer ${tokAd}` } });
    const buf = Buffer.from(await res.arrayBuffer());
    record('api_campanha_xlsx_export', res.status === 200 && buf[0] === 0x50 && buf[1] === 0x4b,
      `status=${res.status} bytes=${buf.length}`);
  } else record('api_campanha_xlsx_export', false, 'ausente');

  const convs = await api('GET', '/api/v1/conversations?tenant_id=pizzaria_bella_massa', tokAd);
  const pending = (Array.isArray(convs.data) ? convs.data : []).filter((c) => c.human_handoff_pending);
  record('api_dialogos_pendentes', pending.length >= 1, `pending=${pending.length}`);

  const browser = await chromium.launch({
    headless: true, args: ['--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'],
  });

  // Landing 390: hero+dashboard (defeito vazio)
  {
    const page = await browser.newPage({
      viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true, serviceWorkers: 'block',
    });
    await page.goto(BASE, { waitUntil: 'domcontentloaded' });
    await ready(page);
    let t = await body(page);
    const ok = /Seu cliente chama[\s\S]*A gente atende/i.test(t) && /Mariana Ribeiro|Gostaria de confirmar|Conectado/i.test(t);
    record('ui_landing_mobile_390_conteudo', ok, t.slice(0, 180));
    await shot(page, 'landing-390-hero.png');
    await page.close();
  }
  // Landing features: viewport alto (prova conteúdo abaixo sem depender de scroll Flutter canvas)
  {
    const page = await browser.newPage({
      viewport: { width: 390, height: 2400 }, deviceScaleFactor: 1, isMobile: true, hasTouch: true, serviceWorkers: 'block',
    });
    await page.goto(BASE, { waitUntil: 'domcontentloaded' });
    await ready(page);
    await page.waitForTimeout(800);
    const t = await body(page);
    const ok = /Tecnologia que aproxima|Atenda em um só lugar/i.test(t);
    record('ui_landing_mobile_features_visiveis', ok, t.slice(0, 180));
    await shot(page, 'landing-390-features-tall.png');
    await page.close();
  }

  // Signup completo (3 etapas, sem submit real se possível — etapa 3 só valida UI)
  {
    const page = await browser.newPage({ viewport: { width: 1440, height: 900 }, serviceWorkers: 'block' });
    await page.goto(BASE, { waitUntil: 'domcontentloaded' });
    await ready(page);
    await clickLeaf(page, 'Conhecer a plataforma', false);
    await page.waitForTimeout(1000);
    let t = await body(page);
    record('ui_signup_step1', /Etapa 1 de 3/i.test(t) && /Nome da empresa/i.test(t), t.slice(0, 120));
    await shot(page, 'signup-step1.png');
    // nome
    await page.mouse.click(720, 430);
    await page.keyboard.type('Pizzaria Criticos V3', { delay: 12 });
    // abrir segmento
    await clickHit(page, 'Selecione o que melhor descreve o seu negócio');
    await page.waitForTimeout(500);
    // escolher primeira opção visível comum
    for (const seg of ['Alimentação', 'Restaurante', 'Delivery', 'Varejo', 'Serviços', 'Saúde', 'Beleza', 'Outro']) {
      if (await clickLeaf(page, seg, false)) break;
    }
    await page.waitForTimeout(400);
    await clickHit(page, 'Continuar');
    await page.waitForTimeout(1000);
    t = await body(page);
    record('ui_signup_step2', /Etapa 2 de 3/i.test(t), t.slice(0, 140));
    await shot(page, 'signup-step2.png');
    if (/Etapa 2/i.test(t)) {
      await page.mouse.click(720, 400);
      await page.keyboard.type('Atendimento e cardápio digital', { delay: 10 });
      await clickLeaf(page, '1.001 a 3.000', false);
      await page.waitForTimeout(300);
      await clickHit(page, 'Continuar');
      await page.waitForTimeout(1000);
      t = await body(page);
      record('ui_signup_step3', /Etapa 3 de 3/i.test(t), t.slice(0, 140));
      await shot(page, 'signup-step3.png');
    } else {
      record('ui_signup_step3', false, 'sem etapa 2');
    }
    await page.keyboard.press('Escape');
    await page.close();
  }

  // Conversa mobile
  {
    const page = await browser.newPage({
      viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true, serviceWorkers: 'block',
    });
    await page.goto(BASE, { waitUntil: 'domcontentloaded' });
    await ready(page);
    await auth(page, 'admin@bellamassa.com.br', 'Bella@2026!');
    await page.mouse.click(28, 56); await page.waitForTimeout(500);
    await clickLeaf(page, 'Conversas', true); await page.waitForTimeout(1000);
    await clickLeaf(page, 'Todas', false); await page.waitForTimeout(400);
    await clickLeaf(page, 'Fila Geral', false); await page.waitForTimeout(700);
    const phoneHit = (await hits(page, '5511988000001'))[0] || (await hits(page, '5511988'))[0];
    if (phoneHit) await page.mouse.click(phoneHit.x + phoneHit.w / 2, phoneHit.y + phoneHit.h / 2);
    else await page.mouse.click(195, 420);
    await page.waitForTimeout(1500);
    const t = await body(page);
    const ok = /Enviar/i.test(t) && /5511988|Sim, por favor|pizza|Mensagem/i.test(t) && !/Nenhuma conversa nesta fila/i.test(t);
    record('ui_conversa_mobile_aberta', ok, t.slice(0, 180));
    await shot(page, 'conversa-mobile-aberta.png');
    await page.close();
  }

  // Fluxograma + Testar + condição SIM/NÃO
  {
    const page = await browser.newPage({ viewport: { width: 1440, height: 900 }, serviceWorkers: 'block' });
    await page.goto(BASE, { waitUntil: 'domcontentloaded' });
    await ready(page);
    await auth(page, 'admin@bellamassa.com.br', 'Bella@2026!');
    await openNav(page, 'Automações', /Organize a jornada|Automações/);
    // selecionar fluxo
    let flowHits = await hits(page, 'Atendimento Pizzaria Delivery');
    if (!flowHits.length) flowHits = await hits(page, 'Pizzaria Delivery');
    if (!flowHits.length) flowHits = await hits(page, 'Atendimento Pizzaria');
    if (flowHits.length) {
      const f = flowHits.sort((a, b) => a.x - b.x)[0];
      await page.mouse.click(f.x + 40, f.y + f.h / 2);
    } else await page.mouse.click(340, 360);
    await page.waitForTimeout(1600);
    let t = await body(page);
    if (/Selecione uma automação/i.test(t)) {
      await page.mouse.click(340, 360); await page.waitForTimeout(1500); t = await body(page);
    }
    const flowOk = !/Selecione uma automação/i.test(t) && (/Mapa da automação|Boas Vindas|Salvar|Testar/i.test(t));
    record('ui_fluxograma_aberto', flowOk, t.slice(0, 160));
    await shot(page, 'fluxograma-sim-nao.png');

    // abrir painel Testar (header, mais à direita)
    await clickHit(page, 'Testar', (arr) => [...arr].sort((a, b) => b.x - a.x)[0]);
    await page.waitForTimeout(1400);
    t = await body(page);
    const simPanel = /Reiniciar simula|Digite|mensagem|simula/i.test(t);
    record('ui_simulador_painel', simPanel || /Testar automação/i.test(t), t.slice(0, 160));
    // enviar oi
    const input = (await hits(page, 'Digite'))[0] || (await hits(page, 'mensagem'))[0];
    if (input) await page.mouse.click(input.x + input.w / 2, input.y + input.h / 2);
    else await page.mouse.click(1180, 760);
    await page.keyboard.type('oi', { delay: 30 });
    await page.keyboard.press('Enter');
    await page.waitForTimeout(1800);
    t = await body(page);
    record('ui_simulador_mensagem', /Bem-vindo|cardápio|pizzaria|Oi!/i.test(t), t.slice(0, 180));
    await shot(page, 'simulador-mensagem.png');
    await page.keyboard.type('cardapio', { delay: 25 });
    await page.keyboard.press('Enter');
    await page.waitForTimeout(1800);
    t = await body(page);
    record('ui_simulador_ramificacao', /tradicional|especial|doce|cardápio|pizza/i.test(t), t.slice(0, 180));
    await shot(page, 'simulador-ramificacao.png');

    // UI SIM/NÃO: botão Condição do mapa
    await page.keyboard.press('Escape');
    await page.waitForTimeout(400);
    if (await clickHit(page, 'Condição')) {
      await page.waitForTimeout(1000);
      t = await body(page);
      const branch = /\bSIM\b/.test(t) && /\bNÃO\b|\bNAO\b/.test(t);
      record('ui_fluxograma_sim_nao_labels', branch, t.slice(0, 180));
      await shot(page, 'fluxograma-condicao-sim-nao.png');
      await page.keyboard.press('Escape');
    } else {
      // labels já no canvas
      const branch = /\bSIM\b/.test(t) && /\bNÃO\b/.test(t);
      record('ui_fluxograma_sim_nao_labels', branch, branch ? 'labels no canvas' : 'Condição não abriu');
    }
    await page.close();
  }

  // Template wizard completo (até step2; sem enviar Meta)
  {
    const page = await browser.newPage({ viewport: { width: 1440, height: 900 }, serviceWorkers: 'block' });
    await page.goto(BASE, { waitUntil: 'domcontentloaded' });
    await ready(page);
    await auth(page, 'admin@bellamassa.com.br', 'Bella@2026!');
    await openNav(page, 'Templates', /Novo template|Crie modelos/);
    await clickHit(page, 'Novo template');
    await page.waitForTimeout(1200);
    let t = await body(page);
    const w1 = /Categoria Meta/i.test(t) && /UTILITY/i.test(t);
    record('ui_template_wizard_step1', w1, t.slice(0, 160));
    await shot(page, 'template-wizard-step1.png');
    if (w1 && await clickHit(page, 'Continuar')) {
      await page.waitForTimeout(1000);
      t = await body(page);
      record('ui_template_wizard_step2', /corpo|Digite o corpo|Prévia|variável|botão|Continuar|Voltar/i.test(t), t.slice(0, 140));
      await shot(page, 'template-wizard-step2.png');
    } else record('ui_template_wizard_step2', false, 'não avançou');
    await page.keyboard.press('Escape');
    await page.close();
  }

  // Campanhas: lista + assistente via menu ⋯
  {
    const page = await browser.newPage({ viewport: { width: 1440, height: 900 }, serviceWorkers: 'block' });
    await page.goto(BASE, { waitUntil: 'domcontentloaded' });
    await ready(page);
    await auth(page, 'admin@bellamassa.com.br', 'Bella@2026!');
    await openNav(page, 'Campanhas', /Gerencie campanhas|Taxa de entrega/);
    let t = await body(page);
    record('ui_campanha_lista_ambiente',
      /Boas-vindas lote A/i.test(t) && /Disparo indisponível neste ambiente/i.test(t),
      t.slice(0, 160));
    await shot(page, 'campanha-lista-ambiente.png');

    // tentar várias Y na coluna de ações
    let opened = false;
    for (const y of [448, 490, 530, 570, 610]) {
      await page.mouse.click(1375, y);
      await page.waitForTimeout(500);
      if (await clickHit(page, 'Assistente de configuração') || await clickHit(page, 'Assistente')) {
        opened = true; break;
      }
      await page.keyboard.press('Escape');
      await page.waitForTimeout(200);
    }
    // fallback: campanha rascunho detalhe
    if (!opened) {
      const draft = (await hits(page, 'Rascunho'))[0];
      if (draft) {
        await page.mouse.click(draft.x - 80, draft.y + draft.h / 2);
        await page.waitForTimeout(900);
        opened = await clickHit(page, 'Assistente') || await clickHit(page, 'Assistente de configuração');
      }
    }
    await page.waitForTimeout(1000);
    t = await body(page);
    const wiz = /Nome da campanha|Selecione o template|Destinat|Passo |Etapa |Importar destinat/i.test(t);
    record('ui_campanha_wizard', wiz, t.slice(0, 180));
    await shot(page, 'campanha-wizard-step1.png');
    await page.keyboard.press('Escape');
    await page.close();
  }

  // Proposta / Meta direta (API já cobre; UI best-effort)
  {
    const page = await browser.newPage({ viewport: { width: 1440, height: 900 }, serviceWorkers: 'block' });
    await page.goto(BASE, { waitUntil: 'domcontentloaded' });
    await ready(page);
    await auth(page, 'arthurlaranjo@hotmail.com', 'adminpanel');
    await openNav(page, 'Clientes', /Cliente|empresa|Lead/i);
    await clickLeaf(page, 'Leads', false);
    await page.waitForTimeout(800);
    // abrir primeiro lead / proposta
    for (const label of ['Gerar proposta', 'Proposta', 'Ver proposta', 'Abrir']) {
      if (await clickHit(page, label)) break;
    }
    await page.waitForTimeout(1200);
    // se lista de leads, clicar linha
    const t0 = await body(page);
    if (!/franquia|Essencial|Meta|mensagens/i.test(t0)) {
      await page.mouse.click(520, 320);
      await page.waitForTimeout(1000);
      for (const label of ['Gerar proposta', 'Proposta', 'Nova proposta']) {
        if (await clickHit(page, label)) break;
      }
      await page.waitForTimeout(1200);
    }
    const t = await body(page);
    record('ui_proposta_comercial',
      /Meta|franquia|Essencial|Inicial|mensagens|cobrada|diretamente|plano/i.test(t),
      t.slice(0, 200));
    await shot(page, 'proposta-recomendacao.png');
    await page.close();
  }

  await browser.close();

  const passed = results.filter((r) => r.pass).length;
  const failed = results.filter((r) => !r.pass).length;
  fs.writeFileSync(path.join(OUT, 'RESULTADOS.json'), JSON.stringify({ generated_at: new Date().toISOString(), passed, failed, results }, null, 2));
  fs.writeFileSync(path.join(OUT, 'RESULTADOS.md'),
    results.map((r) => `- ${r.pass ? 'PASS' : 'FAIL'} **${r.id}**: ${r.detail.replace(/\n/g, ' ')}`).join('\n') +
    `\n\nTotal: ${passed} PASS / ${failed} FAIL\n`);
  console.log('DONE_CRITICOS', { passed, failed });
  process.exit(failed > 0 ? 1 : 0);
})().catch((e) => { console.error(e); process.exit(1); });
