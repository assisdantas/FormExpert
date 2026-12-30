# FormExpert

Pacote para a IDE Lazarus (Free Pascal) que adiciona **Tools > FormExpert...** ao
menu. Um wizard multi-step lê os campos de um ou mais `TSQLQuery` (ou qualquer
`TDataSet`) do formulário ativo ou de um `TDataModule`, sugere o componente visual adequado para cada
campo e gera os componentes diretamente no form designer.

## Funcionalidades

- Geração automática de componentes a partir dos `FieldDefs`/`Fields` do dataset,
  com sugestão de componente por tipo de campo (editável pelo usuário).
- Leitura das propriedades dos campos: rótulo (`DisplayLabel`), `Visible`,
  `ReadOnly`, casas decimais e campos calculados ou lookup. Ocultos vêm
  desmarcados; calculados, como somente leitura e sem validação. Um campo lookup
  recebe um `TDBLookupComboBox`.
- Regras de sugestão suas, por nome, tipo e tamanho do campo (botão **Regras...**
  no passo 3). Exemplo: texto de tamanho 1 vira `TDBCheckBox` com os valores S e
  N. As regras valem para todos os projetos.
- Opções por componente (botão **Opções...**): casas decimais do
  `TFloatSpinEdit`, valores da caixa de seleção e lista do `TDBLookupComboBox`.
- Escolha e ordem dos campos no passo 3. Se o dataset mudar, o que você não
  alterou acompanha a mudança.
- Dois modos: **data-aware** (`TDBEdit`, `TDBCheckBox`, `TDBMemo`...) ou
  **controles comuns** (`TEdit`, `TCheckBox`, `TMemo`...).
- Criação automática de um `TDataSource` vinculado ao dataset quando nenhum já
  existe no formulário, associando-o aos componentes data-aware gerados.
- Organização em colunas, abas (`TPageControl`/`TTabSheet`) ou grupos
  (`TGroupBox`), com `TScrollBox` quando os campos não cabem no formulário.
- Validação de campos (obrigatório, min/max): gera na classe do form uma função
  `Validar<NomeDoDataset>: Boolean`, a ser chamada antes de gravar. Ao gerar de
  novo, a função é atualizada, a não ser que você a tenha editado.
- Suporte a múltiplas `TSQLQuery` no mesmo formulário.
- Datasets de `TDataModule` do projeto, desde que ele esteja aberto no designer.
  Um `TDataSource` já existente no próprio DataModule é reaproveitado.
- Reaproveitamento de componentes já existentes ao regerar (pelo
  vínculo `DataSource`/`DataField`). Os controles comuns não têm esse vínculo; o
  dataset e o campo de cada um ficam registrados no arquivo do projeto (`.lpi`).
  Sem registro, vale o nome gerado, ex.: `EditNOME`.
- Comparação com o que já está no formulário: o passo 7 lista controles de campos
  que não existem mais, componentes diferentes do escolhido e mudanças de rótulo,
  tamanho, casas decimais e somente leitura. Só muda o que você marcar, e excluir
  pede confirmação.
- Escolha de onde gerar: formulário, painel, aba, grupo ou `TScrollBox`. No modo
  automático, campos novos entram junto dos que o dataset já tem, e abas e
  grupos existentes com o mesmo título são aproveitados.
- Largura proporcional ao tamanho do campo (opcional), e rótulos longos quebrados
  em linhas para não invadir a coluna ao lado.
- Os campos são colocados na maior área livre desse lugar, sem cobrir painéis
  nem controles existentes.
- Se a criação de um componente falhar, tudo é desfeito e o formulário continua
  como estava.
- Preview visual do formulário antes de aplicar as mudanças, com os controles que
  já existem, os campos novos e os que serão ligados de novo.
- Presets: guarde as opções do wizard com um nome (botão **Salvar preset...** no
  passo 7) e aplique no passo 1 em qualquer formulário. Se incluir as opções dos
  campos, elas valem para campos de mesmo nome, seja qual for o dataset. Já vêm
  três: cadastro simples, cadastro em abas e filtro de pesquisa.
- Import/export da configuração do wizard como JSON, para reutilizar o mesmo
  mapeamento em outros formulários. O arquivo tem versão de formato: os antigos
  são convertidos ao abrir, e um com erro ou de uma versão mais nova é recusado
  com o motivo.

Os presets ficam na pasta `formexpert_presets`, dentro da pasta de configuração da
IDE. São arquivos `.json` comuns: para levar um a outra máquina, copie o arquivo.

## Instalar

```
Lazarus IDE > Packages > Open Package File...
  → abrir formexpert.lpk
  → Compile  (Ctrl+F9 dentro do package editor)
  → Install  (botão Install no package editor)
  → Lazarus reinicia e o menu Tools > FormExpert... aparece
```

Para recompilar após alterações no código:

```
Packages > Rebuild IDE...
```

## Uso

1. Abra um formulário no designer. O `TSQLQuery` (ou outro `TDataSet`) já
   configurado pode estar nele ou em um `TDataModule` também aberto.
2. **Tools > FormExpert...**
3. Siga os 7 passos do wizard: tipo de componente, dataset(s), mapeamento de
   campos, layout, validação, preview e confirmação.
4. Clique em **Gerar** — os componentes são criados no form designer via
   `FormEditingHook`, e o Undo do Lazarus remove os componentes criados.

## Testes

```
lazbuild tests\formexpert_tests.lpi
tests\lib\formexpert_tests.exe -a --format=plain
```

## Requisitos

- Lazarus IDE com `IDEIntf` e `CodeTools` (qualquer versão recente).
- Free Pascal em modo `{$mode objfpc}{$H+}`.
