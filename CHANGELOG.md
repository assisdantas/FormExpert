# Histórico de alterações

As versões seguem `MAIOR.MENOR.CORREÇÃO`. A mesma versão aparece no pacote
(`formexpert.lpk`), em **Packages > Install/Uninstall Packages...** no Lazarus.

## 1.0.0 — 2026-12-30

Primeira versão numerada.

### Geração
- Lê os campos de um ou mais datasets do formulário ou de um `TDataModule` e cria
  controles data-aware ou comuns no designer.
- Usa o contêiner escolhido e a área livre dele, sem cobrir o que já existe.
- Desfaz tudo se algo falhar. Depois de gerar, um único Desfazer reverte tudo.
- Gera a função `Validar<Dataset>` com as regras do passo 5.

### Campos e sugestões
- Aproveita rótulo, visibilidade, somente leitura, casas decimais e lookup do
  dataset.
- Permite escolher e ordenar os campos.
- Aceita regras de sugestão próprias, por nome, tipo e tamanho do campo.
- Tem opções de casas decimais, valores da caixa de seleção (como S e N) e lista
  do `TDBLookupComboBox`.

### Atualização de formulários
- Compara o formulário com o dataset e aplica só as mudanças marcadas. Excluir
  pede confirmação.

### Layout
- Organiza em colunas, abas ou grupos, com largura proporcional ao tamanho do
  campo e quebra de rótulos longos.

### Configurações
- Presets reutilizáveis em qualquer formulário.
- Exporta e importa JSON com versão de formato (2). Arquivos sem versão são
  convertidos ao abrir.
