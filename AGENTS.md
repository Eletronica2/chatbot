# Diretrizes de trabalho do Atende Aí

- Economizar tokens em todas as tarefas.
- Investigar somente arquivos diretamente relacionados à solicitação.
- Reutilizar componentes, serviços e testes existentes.
- Evitar diagnósticos repetidos, relatórios, documentação adicional e logs extensos.
- Entregar apenas resumo final das alterações, testes e impedimentos.
- Preservar alterações locais não relacionadas à tarefa.
- Nunca publicar arquivos não versionados, mocks, seeds ou credenciais de homologação.
- Utilizar os scripts de build/deploy existentes e worktree limpa do commit autorizado.
- Utilizar o Flutter existente em `/home/arthur/flutter/bin/flutter`.
- Executar comandos longos com timeout e sem pipes que ocultem o progresso.
- Não alterar configurações de produção ou integrações fora do escopo autorizado.
- Não realizar disparos, cobranças ou emissões fiscais reais sem autorização.
- Bloquear deploy se a renderização real no navegador não estiver comprovada.
- Antes de rsync --delete, revisar os arquivos que serão removidos e abortar se algum asset necessário não estiver versionado e presente no build.
- Manter versionados todos os recursos necessários em produção, incluindo favicon, PWA, logos e páginas públicas.
- Preparar e verificar rollback da versão publicada antes de cada deploy.
