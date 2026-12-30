# FormExpert

Pacote para a IDE Lazarus (Free Pascal) que adiciona **Tools > FormExpert...** ao
menu. Um wizard multi-step lê os campos de um ou mais `TSQLQuery` (ou qualquer
`TDataSet`) do formulário ativo ou de um `TDataModule`, sugere o componente visual
adequado para cada campo e gera os componentes diretamente no form designer.

Versão 1.0.0 · [Histórico de alterações](CHANGELOG.md) · [Licença MIT](LICENSE)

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

## Compatibilidade

| Lazarus | Free Pascal | Sistema | Situação |
|---|---|---|---|
| 4.8 | 3.2.2 | Windows, 32 bits | Testado na IDE |
| 4.8 | 3.2.2 | Windows, 64 bits | Testado na IDE |

Outras versões e sistemas podem funcionar, mas não foram testados.

O pacote depende de `IDEIntf`, `CodeTools`, `LCL`, `FCL` e `DateTimeCtrls`, que já
vêm com o Lazarus.

## Instalar

1. Baixe ou clone este repositório numa pasta fixa: a IDE compila o pacote a
   partir dela.
2. No Lazarus, abra **Packages > Open Package File...** e escolha
   `formexpert.lpk`.
3. Clique em **Compile** e depois em **Use > Install**.
4. Confirme a recompilação da IDE. Ela reinicia com o menu
   **Tools > FormExpert...**.

Para atualizar, baixe a versão nova na mesma pasta e use
**Packages > Rebuild IDE...**. Para remover, use
**Packages > Install/Uninstall Packages...**.

## Uso

1. Abra um formulário no designer. O `TSQLQuery` (ou outro `TDataSet`) pode estar
   nele ou em um `TDataModule` também aberto.
2. O dataset precisa ter campos: crie-os no editor de campos (duplo clique no
   dataset) ou conecte o banco em tempo de projeto.
3. Abra **Tools > FormExpert...** e siga os passos:

| Passo | O que você faz |
|---|---|
| 1. Modo | Escolhe data-aware ou controles comuns; aplica um preset ou importa um JSON |
| 2. Dataset | Marca um ou mais datasets |
| 3. Campos | Escolhe, ordena e ajusta componente, rótulo, dica, aba e grupo |
| 4. Layout | Define colunas, abas ou grupos, e onde gerar |
| 5. Validação | Define obrigatório, mínimo e máximo |
| 6. Preview | Confere como o formulário vai ficar |
| 7. Confirmar | Revisa o resumo, marca as mudanças em controles existentes e gera |

4. Clique em **Gerar**. Se não gostar do resultado, um Desfazer no designer remove
   os controles criados. O código da função de validação fica na unit.

### Usar a validação gerada

A função mostra uma mensagem no primeiro problema e devolve `False`. Chame-a antes de
gravar:

```pascal
procedure TFormClientes.BtnSalvarClick(Sender: TObject);
begin
  if not ValidarSQLQuery1 then Exit;
  SQLQuery1.Post;
end;
```

### Regerar depois de mudar o banco

Atualize os campos do dataset e abra o wizard de novo. Os controles existentes são
mantidos, os campos novos entram junto deles, e o passo 7 lista o que mudou. Um
campo renomeado aparece como um removido e um novo.

## Arquivos de configuração

Na pasta de configuração da IDE, valendo para todos os projetos:

- `formexpert_rules.json`: suas regras de sugestão.
- `formexpert_presets`: seus presets, um arquivo por preset.

O JSON exportado fica ao lado da unit, como `<unit>.formexpert.json`. Ele e os
presets usam o mesmo formato:

| Chave | Conteúdo |
|---|---|
| `version` | Versão do formato, hoje 2. Sem ela, o arquivo é lido como versão 1 |
| `mode` | `dataAware` ou `standard` |
| `layoutMode` | `columns`, `tabs` ou `groups` |
| `columnCount`, `useScrollBox`, `usePageControl`, `proportionalWidth` | Opções do passo 4 |
| `generateEventStubs`, `generateValidation`, `exportJsonAfterGenerate` | Opções do passo 7 |
| `queries` | Datasets, cada um com seus `fields` (vazio em um preset sem opções de campos) |

## Limitações

- Não gera telas de mestre/detalhe nem `TDBGrid`.
- A validação não tem máscaras, expressões regulares nem regras condicionais.
- Ao trocar um componente existente por outro, os eventos do antigo não passam
  para o novo.

## Testes

```
lazbuild tests\formexpert_tests.lpi
tests\lib\formexpert_tests.exe -a --format=plain
```

Os testes não precisam da IDE aberta.

## Licença

[MIT](LICENSE).
