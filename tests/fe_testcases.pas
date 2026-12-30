unit fe_testcases;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, fpcunit, testregistry, DB, BufDataset, Controls, StdCtrls,
  Forms, DBCtrls, ExtCtrls, ComCtrls, Spin, FormEditingIntf, PropEdits, CodeCache, CodeToolManager,
  FE_Types, FE_FieldMapper, FE_WizardModel, FE_LayoutEngine, FE_JsonSerializer,
  FE_QueryInspector, FE_ReuseDetector, FE_SourceWriter, FE_ValidationBuilder,
  FE_ComponentGenerator, FE_TargetFinder, FE_SuggestionRules,
  FE_FormDiff, FE_Presets;

type
  { Stands in for the form editor of the IDE; only what the generator calls. }
  TFakeFormEditor = class(TAbstractFormEditor)
  public
    FailAt:  Integer;   // the n-th component cannot be created; 0 = never
    Created: Integer;
    function CreateUniqueComponentName(AComponent: TComponent): string; override;
    function CreateComponent(ParentComp: TComponent; TypeClass: TComponentClass;
      const AUnitName: shortstring; X, Y, W, H: Integer;
      DisableAutoSize: boolean): TComponent; override;
  end;

  TFakeDesigner = class(TIDesigner)
  public
    constructor Create(ARoot: TComponent);
    procedure Modified; override;
  end;

  TFormExpertTests = class(TTestCase)
  private
    FModel: TFEWizardModel;
    procedure AddQuery(const AName: string; ACount: Integer);
    procedure EditField(AQuery, AField: Integer; const AClass, ATab, AGroup: string);
    procedure CheckNoOverlap(const APlan: TFELayoutPlan);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure SuggestCaption;
    procedure ClassFollowsMode;
    procedure RefreshSuggestionsKeepsOverrides;
    procedure ReadFields;
    procedure ReadFieldProperties;
    procedure MergeFollowsDataset;
    procedure MergeKeepsUserSettings;
    procedure MergeKeepsOrder;
    procedure MergeWithOldFile;
    procedure MoveField;
    procedure JsonFieldChoices;
    procedure ValidationSkipsFields;
    procedure ReplaceMethodInSource;
    procedure LayoutColumns;
    procedure LayoutTallControlsDoNotOverlap;
    procedure LayoutTabs;
    procedure LayoutGroups;
    procedure LayoutScrollBoxOnlyWhenNeeded;
    procedure LayoutSkipsExisting;
    procedure JsonRoundTrip;
    procedure JsonOldLimits;
    procedure JsonMissingValidationIsClean;
    procedure JsonInvalid;
    procedure JsonVersions;
    procedure JsonProblems;
    procedure PresetWithFields;
    procedure PresetWithoutFields;
    procedure PresetNames;
    procedure MissingLookupsAreDropped;
    procedure ReuseStandardIgnoresSuffix;
    procedure ReuseDataAwareChecksBinding;
    procedure ValidationDataAware;
    procedure ValidationStandard;
    procedure ValidationNothing;
    procedure AddMethodToSource;
    procedure FillEmptyMethods;
    procedure DataModulePaths;
    procedure JsonErrorKeepsModel;
    procedure ReuseExactNameFirst;
    procedure ReuseOtherDatasetsControl;
    procedure LargeIntHasNoSpinEdit;
    procedure MergeKeepsNumberRules;
    procedure RulesFirstMatchWins;
    procedure RulesKeepOverrides;
    procedure RulesFile;
    procedure RulesProblems;
    procedure JsonFieldOptions;
    procedure LayoutLongLabel;
    procedure LayoutProportional;
    procedure JsonProportional;
    procedure RuleNotes;
  end;

  { The generator on a real form, with a fake form editor. }
  TGeneratorTests = class(TTestCase)
  private
    FEditor:   TFakeFormEditor;
    FForm:     TForm;
    FDesigner: TFakeDesigner;
    FModel:    TFEWizardModel;
    FGen:      TFEComponentGenerator;
    FDataset:  TBufDataset;
    procedure AddDataset(const AName: string; const AFields: array of string);
    function  Block(AClass: TControlClass; X, Y, W, H: Integer;
      AAlign: TAlign = alNone): TControl;
    { A named container on AParent, or on the form if nil. }
    function  Container(AClass: TWinControlClass; const AName: string;
      X, Y, W, H: Integer; AParent: TWinControl = nil): TWinControl;
    function  ParentOf(const AControl: string): string;
    function  Snapshot: string;
    procedure CheckNothingCovered;
    { The texts of the changes; those that contain AMark get selected. }
    function  Compare(const AMark: string = '-'): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure GenerateBindsAndRebinds;
    procedure AreaBetweenPanels;
    procedure AreaAboveLooseButton;
    procedure AreaBesideButtonColumn;
    procedure AreaIsFastWithManyControls;
    procedure ClientAlignedLeavesNoRoom;
    procedure FullFormGoesBelow;
    procedure EveryFailureUndoesEverything;
    procedure UnknownClassStopsBefore;
    procedure SecondDatasetGetsItsOwnControls;
    procedure ContainerFilledPanel;
    procedure ContainerChosen;
    procedure ContainerUnknownIsAutomatic;
    procedure ContainerFullChosenIsRefused;
    procedure ContainerFullPanelIsLeft;
    procedure ContainerOfExistingFields;
    procedure ContainerPagesByCaption;
    procedure ContainerGroupByCaption;
    procedure ContainerScrollBox;
    procedure ContainerFailureUndoesPages;
    procedure ContainerList;
    procedure PreviewOfExisting;
    procedure ExcludedFieldsAreLeftOut;
    procedure ReadOnlyFields;
    procedure DecimalsOfSpinEdit;
    procedure CheckBoxValues;
    procedure LookupList;
    procedure LookupWithoutList;
    procedure LookupListMissing;
    procedure DiffOfFreshFormIsEmpty;
    procedure DiffProperties;
    procedure DiffRemovedField;
    procedure DiffRemovedStandard;
    procedure DiffReplace;
    procedure DiffReplaceFailureUndoes;
    procedure DiffKeepsSelection;
    procedure AdoptsExistingClass;
    procedure LongLabelsStayInTheirColumn;
    procedure LongCheckBoxIsCut;
  end;

implementation

function TFakeFormEditor.CreateUniqueComponentName(AComponent: TComponent): string;
var
  N: Integer;
begin
  N := 1;
  repeat
    Result := Copy(AComponent.ClassName, 2, MaxInt) + IntToStr(N);
    Inc(N);
  until AComponent.Owner.FindComponent(Result) = nil;
end;

function TFakeFormEditor.CreateComponent(ParentComp: TComponent;
  TypeClass: TComponentClass; const AUnitName: shortstring; X, Y, W, H: Integer;
  DisableAutoSize: boolean): TComponent;
var
  Root: TComponent;
begin
  Inc(Created);
  if Created = FailAt then Exit(nil);
  Root := ParentComp;
  if Root.Owner <> nil then Root := Root.Owner;
  Result := TypeClass.Create(Root);
  Result.Name := CreateUniqueComponentName(Result);
  if Result is TControl then
  begin
    TControl(Result).SetBounds(X, Y, W, H);
    TControl(Result).Parent := ParentComp as TWinControl;
  end;
end;

constructor TFakeDesigner.Create(ARoot: TComponent);
begin
  inherited Create;
  FLookupRoot := ARoot;
end;

procedure TFakeDesigner.Modified;
begin
end;

procedure TFormExpertTests.SetUp;
begin
  FModel := TFEWizardModel.Create;
end;

procedure TFormExpertTests.TearDown;
begin
  FModel.Free;
end;

procedure TFormExpertTests.AddQuery(const AName: string; ACount: Integer);
var
  Q: TFEQueryConfig;
  I: Integer;
begin
  Q := Default(TFEQueryConfig);
  Q.QueryComponentName := AName;
  Q.TabCaption := AName;
  SetLength(Q.Fields, ACount);
  for I := 0 to ACount - 1 do
  begin
    Q.Fields[I].FieldName      := 'F' + IntToStr(I);
    Q.Fields[I].LabelCaption   := 'Campo ' + IntToStr(I);
    Q.Fields[I].FieldKind      := fkString;
    Q.Fields[I].ComponentClass := 'TDBEdit';
    Q.Fields[I].SuggestedClass := 'TDBEdit';
    Q.Fields[I].Width          := FE_CTRL_W;
    Q.Fields[I].Height         := FE_CTRL_H;
  end;
  FModel.AddQuery(Q);
end;

procedure TFormExpertTests.EditField(AQuery, AField: Integer; const AClass,
  ATab, AGroup: string);
var
  Q: TFEQueryConfig;
begin
  Q := FModel.GetQuery(AQuery);
  Q.Fields[AField].ComponentClass := AClass;
  Q.Fields[AField].TabName        := ATab;
  Q.Fields[AField].GroupName      := AGroup;
  FModel.SetQuery(AQuery, Q);
end;

procedure TFormExpertTests.CheckNoOverlap(const APlan: TFELayoutPlan);
var
  P, G, I, J: Integer;
  R: TRect;
begin
  for P := 0 to High(APlan.Pages) do
    for G := 0 to High(APlan.Pages[P].Groups) do
      with APlan.Pages[P].Groups[G] do
        for I := 0 to High(Items) do
        begin
          AssertTrue('inside the width', Items[I].CtrlRect.Right <= FModel.TargetWidth);
          AssertFalse('own label', IntersectRect(R, Items[I].LabelRect, Items[I].CtrlRect));
          for J := I + 1 to High(Items) do
          begin
            AssertFalse('ctrl/ctrl', IntersectRect(R, Items[I].CtrlRect, Items[J].CtrlRect));
            AssertFalse('ctrl/label', IntersectRect(R, Items[I].CtrlRect, Items[J].LabelRect));
          end;
        end;
end;

procedure TFormExpertTests.SuggestCaption;
begin
  AssertEquals('Valor Venda Bruto', TFEFieldMapper.SuggestCaption('VALOR_VENDA_BRUTO'));
  AssertEquals('Data Nascimento', TFEFieldMapper.SuggestCaption('dataNascimento'));
end;

procedure TFormExpertTests.ClassFollowsMode;
begin
  AssertEquals('TMemo', TFEFieldMapper.AdaptClassToMode('TDBMemo', fkString, cmStandard));
  AssertEquals('TDBMemo', TFEFieldMapper.AdaptClassToMode('TMemo', fkString, cmDataAware));
  AssertEquals('no counterpart', 'TSpinEdit',
    TFEFieldMapper.AdaptClassToMode('TDBText', fkInteger, cmStandard));
  AssertEquals('third party', 'TJvEdit',
    TFEFieldMapper.AdaptClassToMode('TJvEdit', fkString, cmStandard));
end;

procedure TFormExpertTests.RefreshSuggestionsKeepsOverrides;
var
  Q: TFEQueryConfig;
begin
  AddQuery('Q', 2);
  Q := FModel.GetQuery(0);
  Q.Fields[0].ComponentClass := 'TDBMemo';
  Q.Fields[0].UserOverridden := True;
  FModel.SetQuery(0, Q);
  FModel.RefreshSuggestions;
  AssertEquals('TDBMemo', FModel.GetQuery(0).Fields[0].ComponentClass);
  FModel.Mode := cmStandard;
  FModel.RefreshSuggestions;
  AssertEquals('TMemo', FModel.GetQuery(0).Fields[0].ComponentClass);
  AssertEquals('TEdit', FModel.GetQuery(0).Fields[1].ComponentClass);
end;

procedure TFormExpertTests.ReadFields;
var
  DS: TBufDataset;
  M: TFEFieldMappings;
begin
  DS := TBufDataset.Create(nil);
  try
    DS.FieldDefs.Add('ID', ftAutoInc, 0, True);
    DS.FieldDefs.Add('NOME', ftString, 60, True);
    DS.FieldDefs.Add('PRECO', ftBCD, 4);
    M := TFEQueryInspector.ReadFieldMappings(DS, cmDataAware);
  finally
    DS.Free;
  end;
  AssertEquals(3, Length(M));
  AssertFalse('autoinc is never required', M[0].ValidationRule.Required);
  AssertTrue(M[1].ValidationRule.Required);
  AssertEquals(60, M[1].ValidationRule.MaxLength);
  AssertEquals('scale is not a length', 0, M[2].ValidationRule.MaxLength);
end;

procedure TFormExpertTests.ReadFieldProperties;
var
  DS: TBufDataset;
  M: TFEFieldMappings;

  procedure Add(AClass: TFieldClass; const AName, ALabel: string;
    AKind: DB.TFieldKind);
  var
    F: TField;
  begin
    F := AClass.Create(DS);
    F.FieldName := AName;
    F.FieldKind := AKind;
    F.Required  := True;
    F.Visible   := AName <> 'OCULTO';
    F.ReadOnly  := AName = 'FIXO';
    if ALabel <> '' then F.DisplayLabel := ALabel;
    F.DataSet := DS;
  end;

begin
  DS := TBufDataset.Create(nil);
  try
    Add(TStringField, 'NOME_CLI', 'Nome do cliente', DB.fkData);
    Add(TStringField, 'NOME_FANTASIA', '', DB.fkData);
    Add(TStringField, 'OCULTO', '', DB.fkData);
    Add(TStringField, 'FIXO', '', DB.fkData);
    Add(TStringField, 'CALC', '', DB.fkCalculated);
    Add(TStringField, 'LOOK', '', DB.fkLookup);
    Add(TBCDField, 'PRECO', '', DB.fkData);
    DS.FieldByName('PRECO').Size := 3;
    Add(TFloatField, 'PESO', '', DB.fkData);
    TFloatField(DS.FieldByName('PESO')).EditFormat := '0.0000';
    Add(TFloatField, 'TOTAL', '', DB.fkData);
    TFloatField(DS.FieldByName('TOTAL')).Currency := True;
    Add(TFloatField, 'TAXA', '', DB.fkData);
    Add(TLargeintField, 'NOTA', '', DB.fkData);
    M := TFEQueryInspector.ReadFieldMappings(DS, cmDataAware);
  finally
    DS.Free;
  end;
  AssertEquals('Nome do cliente', M[0].LabelCaption);
  AssertFalse(M[0].Excluded);
  AssertFalse(M[0].ReadOnly);
  AssertEquals(TFEFieldMapper.SuggestCaption('NOME_FANTASIA'), M[1].LabelCaption);
  AssertTrue('hidden', M[2].Excluded);
  AssertTrue('read-only', M[3].ReadOnly);
  AssertTrue('the rule applies if it becomes editable', M[3].ValidationRule.Required);
  AssertTrue(M[4].Source.Origin = foCalculated);
  AssertTrue(M[4].ReadOnly);
  AssertFalse(M[4].Excluded);
  AssertFalse('calculated is never required', M[4].ValidationRule.Required);
  AssertTrue(M[5].Source.Origin = foLookup);
  AssertFalse('a TDBLookupComboBox can change it', M[5].ReadOnly);
  AssertEquals(3, M[6].Source.Decimals);
  AssertEquals('from EditFormat', 4, M[7].Source.Decimals);
  AssertEquals('currency', 2, M[8].Source.Decimals);
  AssertEquals('unknown', -1, M[9].Source.Decimals);
  AssertTrue('64 bits', M[10].FieldKind = fkLargeInt);
  AssertEquals(-1, M[0].Source.Decimals);
end;

function NewField(const AName: string; AMaxLength: Integer): TFEFieldMapping;
begin
  Result := Default(TFEFieldMapping);
  Result.FieldName      := AName;
  Result.FieldKind      := fkString;
  Result.LabelCaption   := AName;
  Result.ComponentClass := 'TDBEdit';
  Result.SuggestedClass := 'TDBEdit';
  Result.ValidationRule.MaxLength := AMaxLength;
  Result.Source.Known     := True;
  Result.Source.Caption   := AName;
  Result.Source.MaxLength := AMaxLength;
end;

function Fields(const AItems: array of TFEFieldMapping): TFEFieldMappings;
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, Length(AItems));
  for I := 0 to High(AItems) do Result[I] := AItems[I];
end;

function NamesOf(const AFields: TFEFieldMappings): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(AFields) do Result := Result + AFields[I].FieldName;
end;

procedure TFormExpertTests.MergeFollowsDataset;
var
  Old, New: TFEFieldMapping;
  M: TFEFieldMappings;
begin
  Old := NewField('A', 60);
  Old.Hint := 'dica';
  New := NewField('A', 80);
  New.LabelCaption := 'Novo';      New.Source.Caption  := 'Novo';
  New.ReadOnly     := True;        New.Source.ReadOnly := True;
  New.Excluded     := True;        New.Source.Hidden   := True;
  New.ValidationRule.Required := True;  New.Source.Required := True;
  M := TFEQueryInspector.MergeFields(Fields([New]), Fields([Old]));
  AssertEquals(80, M[0].ValidationRule.MaxLength);
  AssertEquals('Novo', M[0].LabelCaption);
  AssertTrue(M[0].ReadOnly and M[0].Excluded and M[0].ValidationRule.Required);
  AssertEquals('dica', M[0].Hint);

  { Another type: the component and the rules start again, the rest stays. }
  New.FieldKind := fkInteger;
  New.ComponentClass := 'TDBText';
  New.Source.MaxLength := 0;
  New.ValidationRule.MaxLength := 0;
  M := TFEQueryInspector.MergeFields(Fields([New]), Fields([Old]));
  AssertEquals('TDBText', M[0].ComponentClass);
  AssertEquals(0, M[0].ValidationRule.MaxLength);
  AssertEquals('dica', M[0].Hint);
end;

procedure TFormExpertTests.MergeKeepsUserSettings;
var
  Old: TFEFieldMapping;
  M: TFEFieldMappings;
begin
  Old := NewField('A', 60);
  Old.LabelCaption := 'Meu';
  Old.Excluded := True;
  Old.ReadOnly := True;
  Old.ValidationRule.Required  := True;
  Old.ValidationRule.MaxLength := 50;
  Old.ValidationRule.MinLength := 45;
  M := TFEQueryInspector.MergeFields(Fields([NewField('A', 80)]), Fields([Old]));
  AssertEquals('Meu', M[0].LabelCaption);
  AssertTrue(M[0].Excluded and M[0].ReadOnly and M[0].ValidationRule.Required);
  AssertEquals(50, M[0].ValidationRule.MaxLength);
  { The field became smaller than the limit of the user. }
  M := TFEQueryInspector.MergeFields(Fields([NewField('A', 40)]), Fields([Old]));
  AssertEquals(40, M[0].ValidationRule.MaxLength);
  AssertEquals(40, M[0].ValidationRule.MinLength);
end;

procedure TFormExpertTests.MergeKeepsOrder;
var
  Old, New: TFEFieldMappings;
begin
  Old := Fields([NewField('C', 0), NewField('A', 0), NewField('X', 0), NewField('B', 0)]);
  New := Fields([NewField('N', 0), NewField('A', 0), NewField('M', 0),
    NewField('B', 0), NewField('C', 0), NewField('D', 0)]);
  { X is gone; N, M and D are new. }
  AssertEquals('NCDAMB', NamesOf(TFEQueryInspector.MergeFields(New, Old)));
  AssertEquals('NAMBCD', NamesOf(TFEQueryInspector.MergeFields(New, nil)));
end;

procedure TFormExpertTests.MergeWithOldFile;
var
  Old, New: TFEFieldMapping;
  M: TFEFieldMappings;
begin
  Old := NewField('A', 60);
  Old.Source := Default(TFEFieldSource);
  Old.LabelCaption := 'Do arquivo';
  New := NewField('A', 40);
  New.Excluded := True;
  New.ReadOnly := True;
  M := TFEQueryInspector.MergeFields(Fields([New]), Fields([Old]));
  AssertEquals('Do arquivo', M[0].LabelCaption);
  AssertTrue(M[0].Excluded and M[0].ReadOnly);
  AssertEquals(40, M[0].ValidationRule.MaxLength);
end;

procedure TFormExpertTests.MoveField;
begin
  AddQuery('A', 3);
  AssertFalse(FModel.MoveField(0, 0, -1));
  AssertFalse(FModel.MoveField(0, 2, 1));
  AssertTrue(FModel.MoveField(0, 0, 1));
  AssertTrue(FModel.MoveField(0, 1, 1));
  AssertEquals('F1F2F0', NamesOf(FModel.GetQuery(0).Fields));
end;

procedure TFormExpertTests.JsonFieldChoices;
var
  Q: TFEQueryConfig;
  Json: string;
begin
  AddQuery('A', 0);
  Q := FModel.GetQuery(0);
  Q.Fields := Fields([NewField('A', 60), NewField('B', 0)]);
  Q.Fields[0].Excluded := True;
  Q.Fields[1].ReadOnly := True;
  Q.Fields[0].Source.Required := True;
  FModel.SetQuery(0, Q);
  Json := TFEJsonSerializer.ModelToJson(FModel);
  FModel.ClearQueries;
  TFEJsonSerializer.JsonToModel(Json, FModel);
  Q := FModel.GetQuery(0);
  AssertTrue(Q.Fields[0].Excluded and not Q.Fields[1].Excluded);
  AssertTrue(Q.Fields[1].ReadOnly and not Q.Fields[0].ReadOnly);
  AssertTrue(Q.Fields[0].Source.Known and Q.Fields[0].Source.Required);
  AssertEquals(60, Q.Fields[0].Source.MaxLength);
  AssertEquals('A', Q.Fields[0].Source.Caption);

  { A file from before these settings. }
  TFEJsonSerializer.JsonToModel('{"queries":[{"fields":[{"fieldName":"X"},' +
    '{"fieldName":"ID","fieldKind":"autoinc"}]}]}', FModel);
  Q := FModel.GetQuery(0);
  AssertFalse(Q.Fields[0].Excluded or Q.Fields[0].ReadOnly or Q.Fields[0].Source.Known);
  AssertTrue(Q.Fields[1].ReadOnly);
end;

procedure TFormExpertTests.ValidationSkipsFields;
var
  Q: TFEQueryConfig;
  S: string;
  I: Integer;
begin
  AddQuery('A', 3);
  Q := FModel.GetQuery(0);
  for I := 0 to 2 do Q.Fields[I].ValidationRule.Required := True;
  Q.Fields[0].Excluded := True;
  Q.Fields[1].ReadOnly := True;
  S := TFEValidationBuilder.BuildMethod('TForm1', Q, cmDataAware);
  AssertEquals(0, Pos('F0', S));
  AssertEquals(0, Pos('F1', S));
  AssertTrue(Pos('F2', S) > 0);
end;

procedure TFormExpertTests.ReplaceMethodInSource;
var
  Buf: TCodeBuffer;
  Error, Before: string;
const
  Body1 = 'function TForm1.Validar: Boolean;'#10'begin'#10'  Result := True;'#10'end;';
  Body2 = 'function TForm1.Validar: Boolean;'#10'var'#10'  Campo: Integer;'#10 +
    'begin'#10'  Campo := 1; // ção'#10'  Result := Campo > 0;'#10'end;';
begin
  Buf := CodeToolBoss.CreateFile('fe_dummy2.pas');
  Buf.Source := 'unit fe_dummy2;'#10'{$mode objfpc}{$H+}'#10'interface'#10 +
    'type'#10'  TForm1 = class(TObject)'#10'  public'#10'    procedure Outro;'#10 +
    '  end;'#10'implementation'#10'procedure TForm1.Outro;'#10'begin'#10'end;'#10'end.'#10;
  AssertEquals('', TFESourceWriter.MethodText(Buf, 'TForm1', 'Validar'));
  AssertFalse(TFESourceWriter.ReplaceMethod(Buf, 'TForm1', 'Validar', Body2));
  AssertTrue(TFESourceWriter.AddMethod(Buf, 'TForm1', 'Validar',
    'function Validar: Boolean;', Body1, Error) = amAdded);
  Before := Buf.Source;
  AssertEquals(TFESourceWriter.Fingerprint(Body1), TFESourceWriter.Fingerprint(
    TFESourceWriter.MethodText(Buf, 'TForm1', 'Validar')));
  AssertTrue(TFESourceWriter.ReplaceMethod(Buf, 'TForm1', 'Validar', Body2));
  AssertEquals(TFESourceWriter.Fingerprint(Body2), TFESourceWriter.Fingerprint(
    TFESourceWriter.MethodText(Buf, 'TForm1', 'Validar')));
  AssertTrue('the other method stays', Pos('procedure TForm1.Outro;', Buf.Source) > 0);
  { And back: nothing else in the unit has changed. }
  AssertTrue(TFESourceWriter.ReplaceMethod(Buf, 'TForm1', 'Validar', Body1));
  AssertEquals(TFESourceWriter.Fingerprint(Before),
    TFESourceWriter.Fingerprint(Buf.Source));
end;

procedure TFormExpertTests.LayoutColumns;
var
  Plan: TFELayoutPlan;
begin
  AddQuery('A', 5);
  AddQuery('B', 3);
  FModel.ColumnCount := 6;   // columns narrower than the default width
  Plan := TFELayoutEngine.BuildPlan(FModel);
  AssertFalse(Plan.UseTabs);
  AssertEquals(1, Length(Plan.Pages));
  AssertEquals(8, Length(Plan.Pages[0].Groups[0].Items));
  CheckNoOverlap(Plan);
end;

procedure TFormExpertTests.LayoutTallControlsDoNotOverlap;
begin
  AddQuery('A', 7);
  EditField(0, 0, 'TDBMemo', '', '');
  EditField(0, 3, 'TDBImage', '', '');
  EditField(0, 4, 'TDBRadioGroup', '', '');
  CheckNoOverlap(TFELayoutEngine.BuildPlan(FModel));
end;

procedure TFormExpertTests.LayoutTabs;
var
  Plan: TFELayoutPlan;
begin
  AddQuery('A', 4);
  AddQuery('B', 2);
  EditField(0, 3, 'TDBEdit', 'Extra', '');
  FModel.LayoutMode := lmTabs;
  Plan := TFELayoutEngine.BuildPlan(FModel);
  AssertTrue(Plan.UseTabs);
  AssertEquals(3, Length(Plan.Pages));
  AssertEquals('Extra', Plan.Pages[1].Caption);
  AssertEquals('every tab starts at the top', FE_MARGIN,
    Plan.Pages[2].Groups[0].Items[0].LabelRect.Top);
end;

procedure TFormExpertTests.LayoutGroups;
var
  Plan: TFELayoutPlan;
begin
  AddQuery('A', 4);
  EditField(0, 1, 'TDBEdit', '', 'Endereço');
  EditField(0, 3, 'TDBEdit', '', 'Endereço');
  FModel.LayoutMode := lmGroups;
  Plan := TFELayoutEngine.BuildPlan(FModel);
  AssertEquals(2, Length(Plan.Pages[0].Groups));
  AssertEquals('Endereço', Plan.Pages[0].Groups[1].Caption);
  AssertEquals(2, Length(Plan.Pages[0].Groups[1].Items));
  AssertTrue(Plan.Pages[0].Groups[1].Bounds.Top >= Plan.Pages[0].Groups[0].Bounds.Bottom);
  CheckNoOverlap(Plan);
end;

procedure TFormExpertTests.LayoutScrollBoxOnlyWhenNeeded;
begin
  AddQuery('A', 4);
  AssertFalse(TFELayoutEngine.BuildPlan(FModel).Pages[0].UseScrollBox);
  FModel.ClearQueries;
  AddQuery('A', 40);
  AssertTrue(TFELayoutEngine.BuildPlan(FModel).Pages[0].UseScrollBox);
  FModel.UseScrollBox := False;
  AssertFalse(TFELayoutEngine.BuildPlan(FModel).Pages[0].UseScrollBox);
end;

procedure TFormExpertTests.LayoutSkipsExisting;
var
  Q: TFEQueryConfig;
begin
  AddQuery('A', 1);
  Q := FModel.GetQuery(0);
  Q.Fields[0].ExistingComponentName := 'DBEditF0';
  FModel.SetQuery(0, Q);
  AssertEquals(0, Length(TFELayoutEngine.BuildPlan(FModel).Pages));
end;

procedure TFormExpertTests.JsonRoundTrip;
var
  Q: TFEQueryConfig;
  Other: TFEWizardModel;
begin
  AddQuery('A', 2);
  Q := FModel.GetQuery(0);
  Q.Fields[0].LabelCaption := 'Endereço "ção" €';
  Q.Fields[0].ValidationRule.HasMin := True;    // 0 is a real limit
  Q.Fields[0].ValidationRule.HasMax := True;
  Q.Fields[0].ValidationRule.MaxValue := 10.5;
  FModel.SetQuery(0, Q);
  FModel.LayoutMode := lmGroups;
  FModel.TargetContainer := 'Painel';
  FModel.GenerateValidation := False;
  Other := TFEWizardModel.Create;
  try
    TFEJsonSerializer.JsonToModel(TFEJsonSerializer.ModelToJson(FModel), Other);
    AssertEquals('Painel', Other.TargetContainer);
    AssertTrue(Other.LayoutMode = lmGroups);
    AssertFalse(Other.GenerateValidation);
    AssertTrue(Other.Imported);
    AssertEquals('Endereço "ção" €', Other.GetQuery(0).Fields[0].LabelCaption);
    AssertTrue(Other.GetQuery(0).Fields[0].ValidationRule.HasMin);
    AssertEquals(10.5, Double(Other.GetQuery(0).Fields[0].ValidationRule.MaxValue), 1e-9);
    AssertFalse(Other.GetQuery(0).Fields[1].ValidationRule.HasMin);
  finally
    Other.Free;
  end;
end;

procedure TFormExpertTests.JsonOldLimits;
begin
  TFEJsonSerializer.JsonToModel('{"columnCount":99,"queries":[{"fields":[' +
    '{"fieldName":"X","validation":{"minValue":0,"maxValue":0}}]}]}', FModel);
  AssertFalse(FModel.GetQuery(0).Fields[0].ValidationRule.HasMax);
  AssertEquals(FE_MAX_COLUMNS, FModel.ColumnCount);
end;

procedure TFormExpertTests.JsonMissingValidationIsClean;
begin
  TFEJsonSerializer.JsonToModel('{"queries":[{"fields":[' +
    '{"fieldName":"X","validation":{"required":true,"maxLength":5}},' +
    '{"fieldName":"Y"}]}]}', FModel);
  AssertFalse(FModel.GetQuery(0).Fields[1].ValidationRule.Required);
  AssertEquals(0, FModel.GetQuery(0).Fields[1].ValidationRule.MaxLength);
end;

procedure TFormExpertTests.JsonVersions;
const
  Config = '"queries":[{"fields":[{"fieldName":"X",' +
    '"validation":{"minValue":0,"maxValue":0}}]}]}';
var
  S: string;
begin
  { Without a version: the look and the meaning it was saved with. }
  TFEJsonSerializer.JsonToModel('{' + Config, FModel);
  AssertFalse(FModel.ProportionalWidth);
  AssertFalse(FModel.GetQuery(0).Fields[0].ValidationRule.HasMin);
  TFEJsonSerializer.JsonToModel('{"proportionalWidth":true,' + Config, FModel);
  AssertTrue(FModel.ProportionalWidth);

  { Now 0/0 is a real limit, and it survives being saved again. }
  TFEJsonSerializer.JsonToModel('{"version":2,' + Config, FModel);
  AssertTrue(FModel.GetQuery(0).Fields[0].ValidationRule.HasMin);
  S := TFEJsonSerializer.ModelToJson(FModel);
  AssertTrue(Pos('"version" : ' + IntToStr(FE_CONFIG_VERSION), S) > 0);
  TFEJsonSerializer.JsonToModel(S, FModel);
  AssertTrue(FModel.GetQuery(0).Fields[0].ValidationRule.HasMax);
end;

procedure TFormExpertTests.JsonProblems;

  procedure Check(const S, AExpected: string);
  begin
    try
      TFEJsonSerializer.JsonToModel(S, FModel);
    except
      on E: EFEJsonError do
      begin
        AssertTrue(E.Message, Pos(AExpected, E.Message) > 0);
        AssertEquals('model kept', 1, FModel.QueryCount);
        AssertEquals('A', FModel.GetQuery(0).QueryComponentName);
        Exit;
      end;
    end;
    Fail('accepted: ' + S);
  end;

  function Fields(const S: string): string;
  begin
    Result := '{"queries":[{"fields":[' + S + ']}]}';
  end;

begin
  AddQuery('A', 1);
  Check('{"version":3,"queries":[]}', 'versão mais nova');
  Check('{"version":0,"queries":[]}', 'versão do formato');
  Check('{"version":"x","queries":[]}', 'danificado');
  Check('{"mode":"web","queries":[]}', '"mode"');
  Check('{"layoutMode":"grid","queries":[]}', '"layoutMode"');
  Check('{"queries":[5]}', 'danificado');
  Check(Fields('{"hint":"x"}'), 'não tem nome');
  Check(Fields('{"fieldName":"X"},{"fieldName":"x"}'), 'repetido');
  Check(Fields('{"fieldName":"X","validation":{"minValue":5,"maxValue":1}}'),
    'mínimo é maior');
end;

{ A folder of its own, below the one of the test program. }
function PresetFolder: string;
begin
  Result := ExtractFilePath(ParamStr(0)) + 'presets_test';
end;

procedure TFormExpertTests.PresetWithFields;
var
  Q: TFEQueryConfig;
  Other: TFEWizardModel;
  Names: TStringList;
begin
  AddQuery('SQLQuery1', 2);
  AddQuery('SQLQuery2', 1);
  Q := FModel.GetQuery(0);
  Q.TabCaption := 'SQLQuery1';
  Q.Fields[0].LabelCaption := 'Razão social';
  FModel.SetQuery(0, Q);
  Q := FModel.GetQuery(1);
  Q.TabCaption := 'Endereço';
  FModel.SetQuery(1, Q);
  FModel.LayoutMode := lmGroups;
  FModel.TargetContainer := 'Painel';

  Other := TFEWizardModel.Create;
  Names := TStringList.Create;
  try
    TFEPresets.Save(FModel, PresetFolder, 'Padrão da empresa', True);
    TFEPresets.List(PresetFolder, Names);
    AssertEquals('Padrão da empresa', Trim(Names.Text));
    AssertEquals('model kept', 'SQLQuery1', FModel.GetQuery(0).QueryComponentName);

    Other.TargetContainer := 'Outro';
    AssertTrue(TFEPresets.Apply(Other, PresetFolder, 'Padrão da empresa'));
    AssertTrue(Other.LayoutMode = lmGroups);
    AssertTrue(Other.Imported);
    AssertEquals('Outro', Other.TargetContainer);
    AssertEquals(2, Other.QueryCount);
    AssertEquals('', Other.GetQuery(0).QueryComponentName);
    AssertEquals('', Other.GetQuery(0).TabCaption);
    AssertEquals('Endereço', Other.GetQuery(1).TabCaption);
    AssertEquals('Razão social', Other.GetQuery(0).Fields[0].LabelCaption);
    AssertEquals(1, TFEQueryInspector.CommonFields(Other.GetQuery(1).Fields,
      FModel.GetQuery(0).Fields));
  finally
    Names.Free;
    Other.Free;
    DeleteFile(TFEPresets.FileNameOf(PresetFolder, 'Padrão da empresa'));
    RemoveDir(PresetFolder);
  end;
end;

procedure TFormExpertTests.PresetWithoutFields;
begin
  AddQuery('A', 2);
  FModel.ColumnCount := 4;
  try
    TFEPresets.Save(FModel, PresetFolder, 'Opcoes', False);
    FModel.ColumnCount := 1;
    AssertFalse(TFEPresets.Apply(FModel, PresetFolder, 'Opcoes'));
    AssertEquals(4, FModel.ColumnCount);
    AssertEquals('fields kept', 1, FModel.QueryCount);
    AssertFalse(FModel.Imported);
  finally
    DeleteFile(TFEPresets.FileNameOf(PresetFolder, 'Opcoes'));
    RemoveDir(PresetFolder);
  end;

  TFEPresets.ApplyBuiltIn(FModel, 2);
  AssertTrue(FModel.Mode = cmStandard);
  AssertFalse(FModel.GenerateValidation);
  TFEPresets.ApplyBuiltIn(FModel, 1);
  AssertTrue(FModel.Mode = cmDataAware);
  AssertTrue(FModel.LayoutMode = lmTabs);
  AssertEquals(1, FModel.QueryCount);
end;

procedure TFormExpertTests.PresetNames;
begin
  AssertEquals('', TFEPresets.NameProblem('Padrão da empresa 2'));
  AssertTrue(TFEPresets.NameProblem(' ') <> '');
  AssertTrue(TFEPresets.NameProblem('..\x') <> '');
  AssertTrue(TFEPresets.NameProblem('a:b') <> '');
  AssertTrue(TFEPresets.NameProblem('nul') <> '');
  AssertTrue(TFEPresets.NameProblem('a.') <> '');
  AssertTrue(TFEPresets.NameProblem('cadastro SIMPLES') <> '');
end;

procedure TFormExpertTests.MissingLookupsAreDropped;
var
  Root: TComponent;
  DS: TBufDataset;
  Fields: TFEFieldMappings;
begin
  Root := TComponent.Create(nil);
  try
    DS := TBufDataset.Create(Root);
    DS.Name := 'Cidades';
    SetLength(Fields, 2);
    Fields[0].LookupDataset := 'Cidades';
    Fields[1].LookupDataset := 'Paises';
    Fields[1].LookupKey     := 'ID';
    TFEQueryInspector.DropMissingLookups(Root, FModel.DataModules, Fields);
    AssertEquals('Cidades', Fields[0].LookupDataset);
    AssertEquals('', Fields[1].LookupDataset);
    AssertEquals('', Fields[1].LookupKey);
  finally
    Root.Free;
  end;
end;

procedure TFormExpertTests.JsonInvalid;

  procedure Check(const S: string);
  begin
    try
      TFEJsonSerializer.JsonToModel(S, FModel);
    except
      on E: EFEJsonError do Exit;
    end;
    Fail('accepted: ' + S);
  end;

begin
  Check('');
  Check('{ nope');
  Check('[1,2]');
  Check('{"a":1}');
end;

procedure TFormExpertTests.ReuseStandardIgnoresSuffix;
var
  Root: TComponent;
  E: TEdit;
  F: TField;
  Q: TFEQueryConfig;
begin
  Root := TComponent.Create(nil);
  try
    FModel.Mode := cmStandard;
    AddQuery('A', 1);
    Q := FModel.GetQuery(0);
    Q.Fields[0].FieldName := 'ID';
    Q.Fields[0].ComponentClass := 'TEdit';
    FModel.SetQuery(0, Q);

    F := TLongintField.Create(Root);
    F.Name := 'AID';
    E := TEdit.Create(Root);
    E.Name := 'EditCLIENTE_ID';
    TFEReuseDetector.Detect(Root, FModel);
    AssertEquals('', FModel.GetQuery(0).Fields[0].ExistingComponentName);

    E := TEdit.Create(Root);
    E.Name := 'EditID';
    TFEReuseDetector.Detect(Root, FModel);
    AssertEquals('EditID', FModel.GetQuery(0).Fields[0].ExistingComponentName);
  finally
    Root.Free;
  end;
end;

procedure TFormExpertTests.ReuseDataAwareChecksBinding;
var
  Root: TComponent;
  E: TDBEdit;
  DS: TBufDataset;
  Src: TDataSource;
begin
  Root := TComponent.Create(nil);
  try
    AddQuery('A', 1);
    AddQuery('B', 1);
    DS := TBufDataset.Create(Root);
    DS.Name := 'B';
    Src := TDataSource.Create(Root);
    Src.DataSet := DS;
    E := TDBEdit.Create(Root);
    E.Name := 'QualquerNome';
    E.DataSource := Src;
    E.DataField := 'F0';
    TFEReuseDetector.Detect(Root, FModel);
    AssertEquals('', FModel.GetQuery(0).Fields[0].ExistingComponentName);
    AssertEquals('QualquerNome', FModel.GetQuery(1).Fields[0].ExistingComponentName);
  finally
    Root.Free;
  end;
end;

procedure TFormExpertTests.ValidationDataAware;
var
  Q: TFEQueryConfig;
  S: string;
begin
  AddQuery('SQLQuery1', 2);
  Q := FModel.GetQuery(0);
  Q.Fields[0].LabelCaption := 'Nome d''água';
  Q.Fields[0].ValidationRule.Required := True;
  Q.Fields[1].FieldKind := fkFloat;
  Q.Fields[1].ValidationRule.HasMin := True;
  Q.Fields[1].ValidationRule.MinValue := 1.5;
  S := TFEValidationBuilder.BuildMethod('TForm1', Q, cmDataAware);
  AssertTrue(Pos('function TForm1.ValidarSQLQuery1: Boolean;', S) = 1);
  AssertTrue('quotes', Pos('d''''água', S) > 0);
  AssertTrue('literal', Pos('.AsFloat < 1.5)', S) > 0);
end;

procedure TFormExpertTests.ValidationStandard;
var
  Q: TFEQueryConfig;
  S: string;
begin
  AddQuery('Q', 1);
  Q := FModel.GetQuery(0);
  Q.Fields[0].ComponentClass := 'TEdit';
  Q.Fields[0].GeneratedName := 'EditF0';
  Q.Fields[0].FieldKind := fkInteger;
  Q.Fields[0].ValidationRule.HasMax := True;
  Q.Fields[0].ValidationRule.MaxValue := 9;
  S := TFEValidationBuilder.BuildMethod('TForm1', Q, cmStandard);
  AssertTrue(Pos('Valor: Double;', S) > 0);
  AssertTrue(Pos('(Valor > 9)', S) > 0);
end;

procedure TFormExpertTests.ValidationNothing;
begin
  AddQuery('Q', 3);
  AssertEquals('', TFEValidationBuilder.BuildMethod('TForm1', FModel.GetQuery(0), cmDataAware));
end;

procedure TFormExpertTests.AddMethodToSource;
var
  Buf: TCodeBuffer;
  Error: string;
const
  Body = 'function TForm1.Validar: Boolean;'#10'begin'#10'  Result := True;'#10'end;';
begin
  Buf := CodeToolBoss.CreateFile('fe_dummy.pas');
  Buf.Source := 'unit fe_dummy;'#10'{$mode objfpc}{$H+}'#10'interface'#10 +
    'uses'#10'  System;'#10'type'#10'  TForm1 = class(TObject)'#10 +
    '  private'#10'  public'#10'  end;'#10'implementation'#10'uses Math;'#10'end.'#10;
  AssertTrue(TFESourceWriter.AddMethod(Buf, 'TForm1', 'Validar',
    'function Validar: Boolean;', Body, Error) = amAdded);
  TFESourceWriter.EnsureUnitInUses(Buf, 'Dialogs');
  AssertTrue('uses', Pos('System, Dialogs', Buf.Source) > 0);
  AssertTrue('after the uses clause',
    Pos('function TForm1.Validar', Buf.Source) > Pos('uses Math;', Buf.Source));
  AssertTrue('declared', Pos('function Validar: Boolean;', Buf.Source) > 0);
  AssertTrue('second time', TFESourceWriter.AddMethod(Buf, 'TForm1', 'Validar',
    'function Validar: Boolean;', Body, Error) = amAlreadyExists);
end;

procedure TFormExpertTests.FillEmptyMethods;
var
  Buf: TCodeBuffer;
  Names: TStringList;
  P: Integer;
begin
  Buf := CodeToolBoss.CreateFile('fe_dummy2.pas');
  Buf.Source := 'unit fe_dummy2;'#10'{$mode objfpc}{$H+}'#10'interface'#10 +
    'type'#10'  TForm1 = class(TObject)'#10 +
    '    procedure EditAChange(Sender: TObject);'#10 +
    '    procedure EditAExit(Sender: TObject);'#10 +
    '    procedure Outro(Sender: TObject);'#10'  end;'#10'implementation'#10 +
    'procedure TForm1.EditAChange(Sender: TObject);'#10'begin'#10#10'end;'#10 +
    'procedure TForm1.EditAExit(Sender: TObject);'#10'begin'#10'  Free;'#10'end;'#10 +
    'procedure TForm1.Outro(Sender: TObject);'#10'begin'#10'end;'#10'end.'#10;
  Names := TStringList.Create;
  try
    Names.Add('EditAChange');
    Names.Add('EditAExit');
    TFESourceWriter.FillEmptyMethods(Buf, 'TForm1', Names);
    P := Pos('// Escreva', Buf.Source);
    AssertTrue('filled', P > Pos('TForm1.EditAChange', Buf.Source));
    AssertTrue('in the first method', P < Pos('TForm1.EditAExit', Buf.Source));
    AssertEquals('only once', 0, Pos('// Escreva', Copy(Buf.Source, P + 1, MaxInt)));
    { A second run finds nothing empty. }
    TFESourceWriter.FillEmptyMethods(Buf, 'TForm1', Names);
    AssertEquals('again', 0, Pos('// Escreva', Copy(Buf.Source, P + 1, MaxInt)));
  finally
    Names.Free;
  end;
  TFESourceWriter.EnsureUnitInImplementation(Buf, 'udm');
  AssertTrue('uses', Pos('udm', Buf.Source) > Pos('implementation', Buf.Source));
end;

procedure TFormExpertTests.DataModulePaths;
var
  Root, Module: TComponent;
  Q1, Q2: TBufDataset;
  Src: TDataSource;
  E: TDBEdit;
  List: TStringList;
  Modules: TFPList;
begin
  Root    := TComponent.Create(nil);
  Module  := TComponent.Create(nil);
  Modules := TFPList.Create;
  List    := nil;
  try
    Root.Name   := 'Form1';
    Module.Name := 'DM';
    Modules.Add(Module);
    Q1 := TBufDataset.Create(Root);
    Q1.Name := 'Q';
    Q2 := TBufDataset.Create(Module);
    Q2.Name := 'Q';
    List := TFEQueryInspector.FindDatasets(Root, Modules);
    AssertEquals('Q,DM.Q', List.CommaText);
    AssertTrue(TFEQueryInspector.FindByPath(Root, Modules, 'Q') = Q1);
    AssertTrue(TFEQueryInspector.FindByPath(Root, Modules, 'dm.q') = Q2);
    AssertTrue(TFEQueryInspector.FindByPath(Root, Modules, 'X.Q') = nil);

    AssertEquals('', TFEQueryInspector.FindDataSourceName(Root, Q2));
    Src := TDataSource.Create(Module);
    Src.Name := 'Src';
    Src.DataSet := Q2;
    AssertEquals('DM.Src', TFEQueryInspector.FindDataSourceName(Root, Q2));

    { Same dataset name on the form and in the module. }
    AddQuery('Q', 1);
    AddQuery('DM.Q', 1);
    E := TDBEdit.Create(Root);
    E.Name := 'E';
    E.DataSource := Src;
    E.DataField := 'F0';
    TFEReuseDetector.Detect(Root, FModel);
    AssertEquals('', FModel.GetQuery(0).Fields[0].ExistingComponentName);
    AssertEquals('E', FModel.GetQuery(1).Fields[0].ExistingComponentName);
    AssertEquals('DM.Q', FModel.NewTabCaption('Q', 'DM.Q'));
    AssertEquals('R', FModel.NewTabCaption('R', 'DM.R'));
    AssertEquals('ValidarDM_Q', TFEValidationBuilder.MethodName(FModel.GetQuery(1)));
  finally
    List.Free;
    Modules.Free;
    Root.Free;
    Module.Free;
  end;
end;

procedure TFormExpertTests.JsonErrorKeepsModel;

  procedure Check(const S: string);
  begin
    try
      TFEJsonSerializer.JsonToModel(S, FModel);
    except
      on E: EFEJsonError do
      begin
        AssertEquals(S, 1, FModel.QueryCount);
        AssertEquals(S, 4, FModel.ColumnCount);
        AssertTrue(S, FModel.Mode = cmDataAware);
        AssertFalse(S, FModel.Imported);
        Exit;
      end;
    end;
    Fail('accepted: ' + S);
  end;

begin
  AddQuery('A', 2);
  FModel.ColumnCount := 4;
  Check('{"mode":"standard","columnCount":1,"queries":[1]}');
  Check('{"mode":"standard","queries":[{"fields":[5]}]}');
  Check('{"queries":[{"fields":[{"fieldName":"X","eventStubs":[{}]}]}]}');
end;

procedure TFormExpertTests.ReuseExactNameFirst;
var
  Root: TComponent;
  Q: TFEQueryConfig;
begin
  Root := TComponent.Create(nil);
  try
    FModel.Mode := cmStandard;
    AddQuery('A', 2);
    Q := FModel.GetQuery(0);
    Q.Fields[0].FieldName := 'TEL';
    Q.Fields[1].FieldName := 'TEL_2';
    Q.Fields[0].ComponentClass := 'TEdit';
    Q.Fields[1].ComponentClass := 'TEdit';
    FModel.SetQuery(0, Q);
    TEdit.Create(Root).Name := 'EditTEL_2';
    TFEReuseDetector.Detect(Root, FModel);
    AssertEquals('', FModel.GetQuery(0).Fields[0].ExistingComponentName);
    AssertEquals('EditTEL_2', FModel.GetQuery(0).Fields[1].ExistingComponentName);
  finally
    Root.Free;
  end;
end;

procedure TFormExpertTests.ReuseOtherDatasetsControl;
var
  Root: TComponent;
  Q: TFEQueryConfig;
  DS: TBufDataset;
begin
  Root := TComponent.Create(nil);
  try
    FModel.Mode := cmStandard;
    AddQuery('Fornecedores', 1);
    Q := FModel.GetQuery(0);
    Q.Fields[0].ComponentClass := 'TEdit';
    FModel.SetQuery(0, Q);
    DS := TBufDataset.Create(Root);
    DS.Name := 'Clientes';
    TEdit.Create(Root).Name := 'EditF0';

    TFEReuseDetector.Detect(Root, FModel);
    AssertEquals('without a record the name decides', 'EditF0',
      FModel.GetQuery(0).Fields[0].ExistingComponentName);

    FModel.ControlOwners.Values['EditF0'] := 'Clientes/F0';
    TFEReuseDetector.Detect(Root, FModel);
    AssertEquals('', FModel.GetQuery(0).Fields[0].ExistingComponentName);

    { The dataset was renamed: its records must not cause duplicates. }
    DS.Name := 'QryClientes';
    TFEReuseDetector.Detect(Root, FModel);
    AssertEquals('EditF0', FModel.GetQuery(0).Fields[0].ExistingComponentName);
  finally
    Root.Free;
  end;
end;

procedure TFormExpertTests.LargeIntHasNoSpinEdit;
var
  L: TStringList;
begin
  AssertEquals('TEdit', TFEFieldMapper.KindToComponentClass(fkLargeInt, cmStandard));
  L := TStringList.Create;
  try
    TFEFieldMapper.KindToAlternatives(fkLargeInt, cmStandard, L);
    AssertTrue(L.IndexOf('TSpinEdit') < 0);
  finally
    L.Free;
  end;
end;

procedure TFormExpertTests.MergeKeepsNumberRules;
var
  Old, New: TFEFieldMapping;
  M: TFEFieldMappings;
begin
  Old := NewField('N', 0);
  Old.FieldKind := fkInteger;
  Old.ComponentClass := 'TSpinEdit';
  Old.ValidationRule.HasMax := True;
  Old.ValidationRule.MaxValue := 50;
  New := NewField('N', 0);
  New.FieldKind := fkLargeInt;
  New.ComponentClass := 'TEdit';
  M := TFEQueryInspector.MergeFields(Fields([New]), Fields([Old]));
  AssertEquals('TEdit', M[0].ComponentClass);
  AssertTrue(M[0].ValidationRule.HasMax);
  AssertEquals(50, Round(M[0].ValidationRule.MaxValue));
end;

function NewRule(const AMask: string; ASize: Integer; const AAware, APlain,
  AValues: string): TFESuggestionRule;
begin
  Result := Default(TFESuggestionRule);
  Result.NameMask       := AMask;
  Result.AnyKind        := True;
  Result.Size           := ASize;
  Result.DataAwareClass := AAware;
  Result.StandardClass  := APlain;
  Result.CheckValues    := AValues;
end;

procedure TFormExpertTests.RulesFirstMatchWins;
var
  Q: TFEQueryConfig;
begin
  AddQuery('Q', 4);
  Q := FModel.GetQuery(0);
  Q.Fields[0].FieldName := 'IND_ATIVO';
  Q.Fields[1].FieldName := 'OUTRO';
  Q.Fields[1].Source.MaxLength := 1;
  Q.Fields[2].FieldName := 'LONGO';
  Q.Fields[3].FieldName := 'IND_N';
  Q.Fields[3].FieldKind := fkInteger;
  FModel.SetQuery(0, Q);
  SetLength(FModel.Rules, 3);
  FModel.Rules[0] := NewRule('ind_*;FL_*', 0, 'TDBCheckBox', '', 'A;I');
  FModel.Rules[0].AnyKind := False;
  FModel.Rules[0].Kind := fkString;
  FModel.Rules[1] := NewRule('', 1, 'TDBRadioGroup', 'TCheckBox', '');
  FModel.Rules[2] := NewRule('IND_*', 0, 'TDBText', 'TMemo', '');
  FModel.RefreshSuggestions;
  Q := FModel.GetQuery(0);
  AssertEquals('TDBCheckBox', Q.Fields[0].SuggestedClass);
  AssertEquals('TDBCheckBox', Q.Fields[0].ComponentClass);
  AssertEquals('A;I', TFEFieldMapper.CheckValuesOf(Q.Fields[0]));
  AssertEquals('TDBRadioGroup', Q.Fields[1].ComponentClass);
  AssertEquals('S;N', TFEFieldMapper.CheckValuesOf(Q.Fields[1]));
  AssertEquals('TDBEdit', Q.Fields[2].ComponentClass);
  AssertEquals('of another kind', 'TDBText', Q.Fields[3].ComponentClass);

  { A rule without a component for this mode is skipped. }
  FModel.Mode := cmStandard;
  FModel.RefreshSuggestions;
  Q := FModel.GetQuery(0);
  AssertEquals('TMemo', Q.Fields[0].ComponentClass);
  AssertEquals('TCheckBox', Q.Fields[1].ComponentClass);
end;

procedure TFormExpertTests.RulesKeepOverrides;
var
  Q: TFEQueryConfig;
begin
  AddQuery('Q', 1);
  Q := FModel.GetQuery(0);
  Q.Fields[0].ComponentClass := 'TDBMemo';
  Q.Fields[0].UserOverridden := True;
  FModel.SetQuery(0, Q);
  SetLength(FModel.Rules, 1);
  FModel.Rules[0] := NewRule('*', 0, 'TDBCheckBox', '', '');
  FModel.RefreshSuggestions;
  AssertEquals('TDBMemo', FModel.GetQuery(0).Fields[0].ComponentClass);
  AssertEquals('TDBCheckBox', FModel.GetQuery(0).Fields[0].SuggestedClass);
end;

procedure TFormExpertTests.RulesFile;
var
  R, Back: TFESuggestionRules;
  Name: string;
begin
  R := nil;
  SetLength(R, 2);
  R[0] := NewRule('IND_*', 0, 'TDBCheckBox', 'TCheckBox', 'S;N');
  R[1] := NewRule('', 1, 'TDBText', '', '');
  R[1].AnyKind := False;
  R[1].Kind := fkLargeInt;
  Name := GetTempFileName('', 'fe');
  try
    TFERuleBook.SaveToFile(R, Name);
    Back := TFERuleBook.LoadFromFile(Name);
  finally
    DeleteFile(Name);
  end;
  AssertEquals(2, Length(Back));
  AssertEquals(TFERuleBook.ToJson(R), TFERuleBook.ToJson(Back));
  AssertTrue(Back[0].AnyKind);
  AssertTrue(Back[1].Kind = fkLargeInt);
  AssertEquals('no file, no rules', 0, Length(TFERuleBook.LoadFromFile(Name)));
end;

procedure TFormExpertTests.RulesProblems;

  procedure Bad(const AJson: string);
  begin
    try
      TFERuleBook.FromJson(AJson);
    except
      on E: EFERulesError do Exit;
    end;
    Fail('accepted: ' + AJson);
  end;

begin
  AssertEquals('', TFERuleBook.Problem(NewRule('A*', 0, 'TDBEdit', '', '')));
  AssertTrue('no component', TFERuleBook.Problem(NewRule('A', 0, '', '', '')) <> '');
  AssertTrue('serves any field', TFERuleBook.Problem(NewRule('', 0, 'TDBEdit', '', '')) <> '');
  AssertTrue('values', TFERuleBook.Problem(NewRule('A', 0, 'TDBEdit', '', 'S')) <> '');
  AssertTrue('equal values', TFERuleBook.Problem(NewRule('A', 0, 'TDBEdit', '', 'S;s')) <> '');
  AssertTrue('class', TFERuleBook.Problem(NewRule('A', 0, 'TDB Edit', '', '')) <> '');
  AssertTrue('mask', TFERuleBook.Problem(NewRule('[A', 0, 'TDBEdit', '', '')) <> '');
  Bad('');
  Bad('{');
  Bad('[]');
  Bad('{}');
  Bad('{"rules":[1]}');
  Bad('{"rules":[{"name":"A"}]}');
end;

procedure TFormExpertTests.JsonFieldOptions;
var
  Q: TFEQueryConfig;
  Json: string;
begin
  AddQuery('Q', 2);
  Q := FModel.GetQuery(0);
  Q.Fields[0].HasDecimals   := True;
  Q.Fields[0].Decimals      := 0;
  Q.Fields[0].CheckValues   := 'A;I';
  Q.Fields[0].LookupDataset := 'Cidades';
  Q.Fields[0].LookupKey     := 'ID';
  Q.Fields[0].LookupDisplay := 'NOME';
  Q.Fields[0].FieldKind     := fkLargeInt;
  FModel.SetQuery(0, Q);
  Json := TFEJsonSerializer.ModelToJson(FModel);
  TFEJsonSerializer.JsonToModel(Json, FModel);
  Q := FModel.GetQuery(0);
  AssertTrue(Q.Fields[0].HasDecimals);
  AssertEquals(0, Q.Fields[0].Decimals);
  AssertEquals('A;I', Q.Fields[0].CheckValues);
  AssertEquals('Cidades/ID/NOME', Q.Fields[0].LookupDataset + '/' +
    Q.Fields[0].LookupKey + '/' + Q.Fields[0].LookupDisplay);
  AssertTrue(Q.Fields[0].FieldKind = fkLargeInt);
  AssertFalse(Q.Fields[1].HasDecimals);
  AssertEquals('', Q.Fields[1].CheckValues);
  AssertEquals(Json, TFEJsonSerializer.ModelToJson(FModel));
end;

procedure TFormExpertTests.LayoutLongLabel;
var
  Q: TFEQueryConfig;
  Plan: TFELayoutPlan;
begin
  AddQuery('Q', 4);
  FModel.TargetWidth := 300;
  Q := FModel.GetQuery(0);
  Q.Fields[1].LabelCaption := 'Percentual de desconto concedido ao cliente na venda';
  FModel.SetQuery(0, Q);
  Plan := TFELayoutEngine.BuildPlan(FModel);
  CheckNoOverlap(Plan);
  with Plan.Pages[0].Groups[0] do
  begin
    AssertTrue('more than one line', Items[1].LabelRect.Bottom -
      Items[1].LabelRect.Top > FE_LABEL_H);
    AssertEquals('controls line up', Items[0].CtrlRect.Top, Items[1].CtrlRect.Top);
    AssertEquals('labels sit on the controls', Items[0].LabelRect.Bottom,
      Items[1].LabelRect.Bottom);
    AssertTrue('in its column', Items[0].LabelRect.Right <= Items[1].LabelRect.Left);
    AssertEquals('the next row is normal', FE_LABEL_H,
      Items[2].CtrlRect.Top - 2 - Items[2].LabelRect.Top);
  end;
  { A single word cannot break. }
  AssertEquals(FE_LABEL_H, TFELayoutEngine.LabelHeight(StringOfChar('W', 90), 50));
  AssertEquals(FE_LABEL_H, TFELayoutEngine.LabelHeight('', 50));
end;

procedure TFormExpertTests.LayoutProportional;
var
  F: TFEFieldMapping;

  function W(AKind: TFEFieldKind; const AClass: string; ASize: Integer): Integer;
  begin
    F.FieldKind := AKind;
    F.ComponentClass := AClass;
    F.ValidationRule.MaxLength := ASize;
    F.Source.MaxLength := 0;
    Result := TFELayoutEngine.ControlWidth(F, True, 300);
  end;

begin
  F := NewField('A', 0);
  F.Width := FE_CTRL_W;
  AssertEquals('never too small', 60, W(fkString, 'TDBEdit', 1));
  AssertTrue(W(fkString, 'TDBEdit', 10) < W(fkString, 'TDBEdit', 20));
  AssertEquals(300, W(fkString, 'TDBEdit', 100));
  AssertEquals('unknown size', 300, W(fkString, 'TDBEdit', 0));
  AssertEquals(300, W(fkMemo, 'TDBMemo', 0));
  AssertTrue(W(fkDate, 'TDBDateTimePicker', 0) < W(fkDateTime, 'TDBDateTimePicker', 0));
  AssertTrue(W(fkInteger, 'TDBEdit', 0) < W(fkLargeInt, 'TDBEdit', 0));
  AssertEquals('the caption needs room', 300, W(fkBoolean, 'TDBCheckBox', 0));
  AssertEquals('fixed', FE_CTRL_W, TFELayoutEngine.ControlWidth(
    NewField('A', 5), False, 300));
  F := NewField('A', 5);
  F.Width := 222;
  AssertEquals('chosen in the file', 222, TFELayoutEngine.ControlWidth(F, True, 300));
  AssertEquals('never beyond the column', 100, TFELayoutEngine.ControlWidth(F, True, 100));
end;

procedure TFormExpertTests.JsonProportional;
var
  Json: string;
begin
  AddQuery('Q', 1);
  AssertTrue(FModel.ProportionalWidth);
  Json := TFEJsonSerializer.ModelToJson(FModel);
  TFEJsonSerializer.JsonToModel(Json, FModel);
  AssertTrue(FModel.ProportionalWidth);
  TFEJsonSerializer.JsonToModel('{"queries":[]}', FModel);
  AssertFalse('older file', FModel.ProportionalWidth);
end;

procedure TFormExpertTests.RuleNotes;
var
  F: TFEFieldMapping;

  function Note(const AClass: string; AMode: TFEComponentMode): string;
  begin
    F.ComponentClass := AClass;
    Result := TFEValidationBuilder.RuleNote(F, AMode);
  end;

begin
  F := NewField('A', 0);
  AssertEquals('no rule', '', Note('TJvEdit', cmStandard));
  F.ValidationRule.Required := True;
  AssertEquals('', Note('TEdit', cmStandard));
  AssertEquals('', Note('TDateTimePicker', cmStandard));
  AssertTrue(Note('TSpinEdit', cmStandard) <> '');
  AssertTrue(Note('TCheckBox', cmStandard) <> '');
  AssertTrue(Note('TJvEdit', cmStandard) <> '');
  AssertEquals('reads the field', '', Note('TJvDBEdit', cmDataAware));
  F.ValidationRule.Required := False;
  F.ValidationRule.HasMax := True;
  AssertEquals('limits are checked', '', Note('TSpinEdit', cmStandard));
  AssertTrue(Note('TJvEdit', cmStandard) <> '');
end;

{ ---- TGeneratorTests ---- }

procedure TGeneratorTests.SetUp;
begin
  FEditor := TFakeFormEditor.Create;
  FormEditingHook  := FEditor;
  GlobalDesignHook := TPropertyEditorHook.Create(nil);
  FForm := TForm.CreateNew(nil);
  FForm.Name := 'Form1';
  FForm.SetBounds(0, 0, 600, 400);
  FForm.HandleNeeded;
  FDesigner := TFakeDesigner.Create(FForm);
  FModel := TFEWizardModel.Create;
  FModel.GenerateValidation := False;   // needs the IDE
  FGen := TFEComponentGenerator.Create(FDesigner);
end;

procedure TGeneratorTests.TearDown;
begin
  FGen.Free;
  FModel.Free;
  FDesigner.Free;
  FForm.Free;
  FreeAndNil(GlobalDesignHook);
  FormEditingHook := nil;
  FEditor.Free;
end;

procedure TGeneratorTests.AddDataset(const AName: string;
  const AFields: array of string);
var
  Q: TFEQueryConfig;
  I: Integer;
begin
  FDataset := TBufDataset(FForm.FindComponent(AName));
  if FDataset = nil then
  begin
    FDataset := TBufDataset.Create(FForm);
    FDataset.Name := AName;
    for I := 0 to High(AFields) do
      FDataset.FieldDefs.Add(AFields[I], ftString, 30);
  end;
  Q := Default(TFEQueryConfig);
  Q.QueryComponentName := AName;
  Q.TabCaption := AName;
  Q.Fields := TFEQueryInspector.ReadFieldMappings(FDataset, FModel.Mode);
  FModel.AddQuery(Q);
end;

function TGeneratorTests.Block(AClass: TControlClass; X, Y, W, H: Integer;
  AAlign: TAlign): TControl;
begin
  Result := AClass.Create(FForm);
  Result.SetBounds(X, Y, W, H);
  Result.Align  := AAlign;
  Result.Parent := FForm;
end;

{ Everything on the form that a generation could change. }
function TGeneratorTests.Snapshot: string;
var
  I: Integer;
  C: TComponent;
begin
  Result := '';
  for I := 0 to FForm.ComponentCount - 1 do
  begin
    C := FForm.Components[I];
    Result := Result + C.Name + ':' + C.ClassName;
    if C is TDBEdit then
      Result := Result + '(' + TDBEdit(C).DataField + ',' +
        BoolToStr(TDBEdit(C).DataSource <> nil, True) + ')';
    Result := Result + ';';
  end;
end;

{ No control directly on the form overlaps another one or leaves the form. }
procedure TGeneratorTests.CheckNothingCovered;
var
  I, J: Integer;
  R: TRect;
begin
  for I := 0 to FForm.ControlCount - 1 do
  begin
    AssertTrue(FForm.Controls[I].Name + ' inside the form',
      (FForm.Controls[I].BoundsRect.Bottom <= FForm.ClientHeight) and
      (FForm.Controls[I].BoundsRect.Right <= FForm.ClientWidth));
    for J := I + 1 to FForm.ControlCount - 1 do
      AssertFalse(FForm.Controls[I].Name + '/' + FForm.Controls[J].Name,
        IntersectRect(R, FForm.Controls[I].BoundsRect, FForm.Controls[J].BoundsRect));
  end;
end;

procedure TGeneratorTests.GenerateBindsAndRebinds;
var
  E: TDBEdit;
begin
  AddDataset('Q', ['A', 'B']);
  E := TDBEdit(Block(TDBEdit, 10, 10, 100, 23));
  E.Name := 'DBEditA';       // generated name, binding lost
  AssertTrue(FGen.Execute(FModel));
  AssertEquals(1, FGen.CreatedCount);
  AssertEquals(1, FGen.ReusedCount);
  AssertEquals('A', E.DataField);
  AssertTrue(E.DataSource.DataSet = FDataset);
  E := FForm.FindComponent('DBEditB') as TDBEdit;
  AssertTrue(E.DataSource.DataSet = FDataset);
  AssertEquals('only the control bound again is reported', 1, FGen.Messages.Count);
  AssertTrue(Pos('DBEditA foi ligado de novo', FGen.Messages.Text) > 0);
  { Bound already: nothing to change or to report. }
  AssertTrue(FGen.Execute(FModel));
  AssertEquals(2, FGen.ReusedCount);
  AssertEquals('', FGen.Messages.Text);
end;

procedure TGeneratorTests.AreaBetweenPanels;
begin
  AddDataset('Q', ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L',
    'M', 'N', 'O', 'P', 'Q', 'R']);
  { A hidden form does not align its controls yet: place them where they end up. }
  Block(TPanel, 0, 0, FForm.ClientWidth, 40, alTop);
  Block(TPanel, 0, FForm.ClientHeight - 50, FForm.ClientWidth, 50, alBottom);
  Block(TPanel, 0, 40, 90, FForm.ClientHeight - 90, alLeft);
  AssertTrue(FGen.Execute(FModel));
  AssertEquals(18, FGen.CreatedCount);
  CheckNothingCovered;
end;

procedure TGeneratorTests.AreaAboveLooseButton;
begin
  AddDataset('Q', ['A', 'B', 'C']);
  Block(TButton, 480, 365, 100, 25);
  AssertTrue(FGen.Execute(FModel));
  AssertEquals('starts at the top', 0, FModel.TargetTop);
  CheckNothingCovered;
end;

procedure TGeneratorTests.AreaBesideButtonColumn;
begin
  AddDataset('Q', ['A', 'B', 'C', 'D', 'E', 'F']);
  Block(TButton, 490, 10, 100, 180);
  Block(TButton, 490, 200, 100, 190);
  AssertTrue(FGen.Execute(FModel));
  AssertEquals(6, FGen.CreatedCount);
  CheckNothingCovered;
end;

procedure TGeneratorTests.AreaIsFastWithManyControls;
var
  I: Integer;
  T: QWord;
begin
  for I := 0 to 299 do
    Block(TLabel, 7 * (I mod 20), 5 + 24 * (I div 20) + I mod 3, 6, 15);
  T := GetTickCount64;
  TFETargetFinder.Assign(FForm, FModel);
  AssertTrue(FModel.TargetLeft >= 139);
  AssertTrue('slow', GetTickCount64 - T < 1000);
end;

procedure TGeneratorTests.ClientAlignedLeavesNoRoom;
var
  Before: string;
begin
  AddDataset('Q', ['A']);
  Block(TMemo, 0, 0, 10, 10, alClient);
  Before := Snapshot;
  AssertFalse(FGen.Execute(FModel));
  AssertTrue(Pos('área livre', FGen.Messages.Text) > 0);
  AssertEquals(Before, Snapshot);
end;

procedure TGeneratorTests.FullFormGoesBelow;
begin
  AddDataset('Q', ['A']);
  Block(TMemo, 0, 0, 600, 390);
  AssertTrue(FGen.Execute(FModel));
  AssertTrue(FModel.TargetTop >= 390);
  AssertTrue('told', Pos('não couberam', FGen.Messages.Text) > 0);
end;

procedure TGeneratorTests.EveryFailureUndoesEverything;
var
  Before: string;
  Total, N: Integer;
  E: TDBEdit;
begin
  FModel.LayoutMode := lmTabs;
  AddDataset('Q', ['A', 'B', 'C']);
  AddDataset('R', ['A', 'D']);
  E := TDBEdit(Block(TDBEdit, 10, 10, 100, 23));
  E.Name := 'DBEditB';
  Before := Snapshot;
  { Fail at the first component, then at the second... until none fails. }
  Total := 0;
  for N := 1 to 100 do
  begin
    FEditor.Created := 0;
    FEditor.FailAt  := N;
    if FGen.Execute(FModel) then
    begin
      Total := N - 1;
      Break;
    end;
    AssertEquals('failure ' + IntToStr(N), Before, Snapshot);
    AssertTrue(Pos('continua como estava', FGen.Messages.Text) > 0);
    AssertEquals(0, FGen.CreatedCount);
  end;
  { 2 TDataSource, 1 TPageControl, 4 controls with labels }
  AssertEquals(11, Total);
  AssertEquals(4, FGen.CreatedCount);
end;

procedure TGeneratorTests.UnknownClassStopsBefore;
var
  Q: TFEQueryConfig;
  Before: string;
begin
  AddDataset('Q', ['A', 'B']);
  Q := FModel.GetQuery(0);
  Q.Fields[1].ComponentClass := 'TNaoExiste';
  FModel.SetQuery(0, Q);
  Before := Snapshot;
  AssertFalse(FGen.Execute(FModel));
  AssertTrue(Pos('B: TNaoExiste', FGen.Messages.Text) > 0);
  AssertEquals(Before, Snapshot);
  Q.Fields[1].ComponentClass := 'TDataSource';   // exists, but is not visual
  FModel.SetQuery(0, Q);
  AssertFalse(FGen.Execute(FModel));
  AssertEquals(0, FEditor.Created);
end;

procedure TGeneratorTests.SecondDatasetGetsItsOwnControls;

  procedure Generate(const AName: string; ACreated, AReused: Integer);
  begin
    FModel.ClearQueries;
    AddDataset(AName, ['NOME', 'TEL', 'TEL_2']);
    AssertTrue(AName, FGen.Execute(FModel));
    AssertEquals(AName + ' created', ACreated, FGen.CreatedCount);
    AssertEquals(AName + ' reused', AReused, FGen.ReusedCount);
  end;

begin
  FModel.Mode := cmStandard;
  FForm.Height := 900;
  Generate('Clientes', 3, 0);
  Generate('Fornecedores', 3, 0);
  Generate('Clientes', 0, 3);
  Generate('Fornecedores', 0, 3);
  AssertEquals('Fornecedores/NOME', FModel.ControlOwners.Values['EditNOME_2']);
  CheckNothingCovered;
end;

function TGeneratorTests.Container(AClass: TWinControlClass; const AName: string;
  X, Y, W, H: Integer; AParent: TWinControl): TWinControl;
begin
  Result := TWinControl(Block(AClass, X, Y, W, H));
  Result.Name := AName;
  if AParent <> nil then Result.Parent := AParent;
end;

function TGeneratorTests.ParentOf(const AControl: string): string;
var
  C: TComponent;
begin
  C := FForm.FindComponent(AControl);
  if C = nil then Exit('(missing)');
  Result := (C as TControl).Parent.Name;
end;

procedure TGeneratorTests.ContainerFilledPanel;
var
  Outer, Inner: TWinControl;
begin
  AddDataset('Q', ['A', 'B']);
  Outer := Container(TPanel, 'Fundo', 0, 0, 600, 400);
  Outer.Align := alClient;
  Inner := Container(TPanel, 'Dentro', 0, 0, 600, 400, Outer);
  Inner.Align := alClient;
  AssertTrue(FGen.Execute(FModel));
  AssertEquals('Dentro', ParentOf('DBEditA'));
  AssertEquals('Dentro', ParentOf('LabelB'));
  AssertEquals('the form is not shown twice', 1, Length(FModel.Areas));
  AssertEquals('', FGen.Messages.Text);
end;

procedure TGeneratorTests.ContainerChosen;
begin
  AddDataset('Q', ['A']);
  Container(TPanel, 'Painel', 0, 0, 280, 200);
  FModel.TargetContainer := 'Painel';
  AssertTrue(FGen.Execute(FModel));
  AssertEquals('Painel', ParentOf('DBEditA'));

  FModel.ClearQueries;
  AddDataset('R', ['X']);
  FModel.TargetContainer := FE_TARGET_FORM;
  AssertTrue(FGen.Execute(FModel));
  AssertEquals('Form1', ParentOf('DBEditX'));
  CheckNothingCovered;
end;

procedure TGeneratorTests.ContainerUnknownIsAutomatic;
begin
  AddDataset('Q', ['A']);
  FModel.TargetContainer := 'DeOutroForm';
  AssertTrue(FGen.Execute(FModel));
  AssertEquals('Form1', ParentOf('DBEditA'));
end;

procedure TGeneratorTests.ContainerFullChosenIsRefused;
var
  Before: string;
  P: TWinControl;
begin
  AddDataset('Q', ['A']);
  P := Container(TPanel, 'Painel', 0, 0, 280, 200);
  Container(TMemo, 'Memo', 0, 0, 280, 200, P).Align := alClient;
  FModel.TargetContainer := 'Painel';
  Before := Snapshot;
  AssertFalse(FGen.Execute(FModel));
  AssertTrue(Pos('"Painel"', FGen.Messages.Text) > 0);
  AssertEquals(Before, Snapshot);
end;

{ The automatic choice takes the free part of the form instead. }
procedure TGeneratorTests.ContainerFullPanelIsLeft;
var
  P: TWinControl;
  E: TDBEdit;
begin
  P := Container(TPanel, 'Painel', 0, 0, 300, 60);
  E := TDBEdit(Container(TDBEdit, 'DBEditA', 4, 4, 290, 50, P));
  AssertTrue(E.Parent = P);
  AddDataset('Q', ['A', 'B', 'C']);
  AssertTrue(FGen.Execute(FModel));
  AssertEquals('Form1', ParentOf('DBEditB'));
  AssertEquals(2, FGen.CreatedCount);
  CheckNothingCovered;
end;

procedure TGeneratorTests.ContainerOfExistingFields;
var
  Pages: TPageControl;
  Sheet: TTabSheet;
begin
  Pages := TPageControl(Container(TPageControl, 'Paginas', 0, 0, 500, 300));
  Sheet := TTabSheet.Create(FForm);
  Sheet.PageControl := Pages;
  Sheet.Name := 'Dados';
  Container(TDBEdit, 'DBEditA', 8, 28, 160, 23, Sheet);
  AddDataset('Q', ['A', 'B']);
  AssertTrue(FGen.Execute(FModel));
  AssertEquals(1, FGen.CreatedCount);
  AssertEquals('Dados', ParentOf('DBEditB'));
  AssertTrue('below the existing field or beside it', not
    TDBEdit(FForm.FindComponent('DBEditB')).BoundsRect.IntersectsWith(
    TDBEdit(FForm.FindComponent('DBEditA')).BoundsRect));
end;

procedure TGeneratorTests.ContainerPagesByCaption;
var
  Pages: TPageControl;
  Sheet: TTabSheet;
  Q: TFEQueryConfig;
begin
  Pages := TPageControl(Container(TPageControl, 'Paginas', 0, 0, 500, 300));
  Sheet := TTabSheet.Create(FForm);
  Sheet.PageControl := Pages;
  Sheet.Name := 'Primeira';
  Sheet.Caption := 'Endereço';
  FModel.LayoutMode := lmTabs;
  FModel.TargetContainer := 'Paginas';
  AddDataset('Q', ['A', 'B']);
  Q := FModel.GetQuery(0);
  Q.Fields[0].TabName := 'Endereço';
  Q.Fields[1].TabName := 'Contato';
  FModel.SetQuery(0, Q);
  AssertTrue(FGen.Execute(FModel));
  AssertEquals('Primeira', ParentOf('DBEditA'));
  AssertEquals(2, Pages.PageCount);
  AssertEquals('Contato', Pages.Pages[1].Caption);
  AssertEquals(Pages.Pages[1].Name, ParentOf('DBEditB'));
end;

procedure TGeneratorTests.ContainerGroupByCaption;
var
  G: TGroupBox;
  Q: TFEQueryConfig;
  I, N: Integer;
begin
  G := TGroupBox(Container(TGroupBox, 'Grupo', 0, 0, 400, 180));
  G.Caption := 'Dados pessoais';
  FModel.LayoutMode := lmGroups;
  AddDataset('Q', ['A']);
  Q := FModel.GetQuery(0);
  Q.Fields[0].GroupName := 'Dados pessoais';
  FModel.SetQuery(0, Q);
  AssertTrue(FGen.Execute(FModel));
  AssertEquals('Grupo', ParentOf('DBEditA'));
  N := 0;
  for I := 0 to FForm.ComponentCount - 1 do
    if FForm.Components[I] is TGroupBox then Inc(N);
  AssertEquals('no second group box', 1, N);
end;

procedure TGeneratorTests.ContainerScrollBox;
var
  Box: TWinControl;
  I: Integer;
begin
  Box := Container(TScrollBox, 'Rolagem', 0, 0, 500, 120);
  Container(TMemo, 'Memo', 0, 0, 300, 100, Box);
  FModel.UseScrollBox := True;
  FModel.TargetContainer := 'Rolagem';
  AddDataset('Q', ['A', 'B', 'C', 'D', 'E', 'F']);
  AssertTrue(FGen.Execute(FModel));
  AssertEquals('Rolagem', ParentOf('DBEditF'));
  AssertTrue(TControl(FForm.FindComponent('DBEditA')).Top >= 100);
  for I := 0 to FForm.ComponentCount - 1 do
    AssertTrue('no scroll box inside', (FForm.Components[I] = Box) or
      not (FForm.Components[I] is TScrollBox));
  AssertEquals('', FGen.Messages.Text);
end;

procedure TGeneratorTests.ContainerFailureUndoesPages;
var
  Pages: TPageControl;
  Before: string;
  N, Total: Integer;
begin
  Pages := TPageControl(Container(TPageControl, 'Paginas', 0, 0, 500, 300));
  FModel.LayoutMode := lmTabs;
  FModel.TargetContainer := 'Paginas';
  AddDataset('Q', ['A']);
  AddDataset('R', ['B']);
  Before := Snapshot;
  Total := 0;
  for N := 1 to 50 do
  begin
    FEditor.Created := 0;
    FEditor.FailAt  := N;
    if FGen.Execute(FModel) then
    begin
      Total := N - 1;
      Break;
    end;
    AssertEquals('failure ' + IntToStr(N), Before, Snapshot);
    AssertEquals(0, Pages.PageCount);
  end;
  AssertEquals('2 TDataSource, 2 controls with labels', 6, Total);
  AssertEquals(2, Pages.PageCount);
end;

procedure TGeneratorTests.ContainerList;
var
  Names, Captions: TStringList;
  P: TWinControl;
begin
  P := Container(TPanel, 'Painel', 0, 0, 280, 200);
  TGroupBox(Container(TGroupBox, 'Grupo', 0, 0, 100, 100, P)).Caption := 'Dados';
  Container(TRadioGroup, 'Opcoes', 300, 0, 100, 100);
  Block(TButton, 300, 200, 60, 25);
  Names    := TStringList.Create;
  Captions := TStringList.Create;
  try
    TFETargetFinder.ListContainers(FForm, Names, Captions);
    AssertEquals('Painel,Grupo', Names.CommaText);
    AssertEquals('Painel > Dados (Grupo)', Captions[1]);
  finally
    Names.Free;
    Captions.Free;
  end;
end;

procedure TGeneratorTests.PreviewOfExisting;
var
  P: TWinControl;
  I, Kept, Rebound, Other: Integer;
begin
  AddDataset('Q', ['A', 'B', 'C']);
  P := Container(TPanel, 'Painel', 300, 10, 280, 100);
  Container(TDBEdit, 'DBEditA', 10, 20, 100, 23, P);
  Container(TButton, 'Botao', 0, 300, 80, 25);
  TFETargetFinder.Assign(FForm, FModel);
  AssertEquals(-1, FModel.GetQuery(0).Fields[0].AreaIndex);
  Kept := 0; Rebound := 0; Other := 0;
  with FModel.Areas[High(FModel.Areas)] do
  begin
    AssertEquals('', Container);
    AssertEquals(3, Length(Existing));
    for I := 0 to High(Existing) do
      case Existing[I].State of
        esKept:    Inc(Kept);
        esRebound:
          begin
            Inc(Rebound);
            AssertEquals('relative to the form', 310, Existing[I].Bounds.Left);
          end;
        esOther:   Inc(Other);
      end;
  end;
  AssertEquals(0, Kept);
  AssertEquals(1, Rebound);
  AssertEquals(2, Other);
end;

procedure TGeneratorTests.ExcludedFieldsAreLeftOut;
var
  Q: TFEQueryConfig;
  E: TDBEdit;
begin
  E := TDBEdit(Container(TDBEdit, 'DBEditC', 10, 300, 100, 23));
  AddDataset('Q', ['A', 'B', 'C']);
  AddDataset('R', ['X']);
  Q := FModel.GetQuery(0);
  Q.Fields[1].Excluded := True;
  Q.Fields[1].ComponentClass := 'TNaoExiste';
  Q.Fields[2].Excluded := True;
  FModel.SetQuery(0, Q);
  Q := FModel.GetQuery(1);
  Q.Fields[0].Excluded := True;
  FModel.SetQuery(1, Q);
  AssertTrue(FGen.Execute(FModel));
  AssertEquals(1, FGen.CreatedCount);
  AssertEquals('its control is not touched', 0, FGen.ReusedCount);
  AssertEquals('', E.DataField);
  AssertTrue(FForm.FindComponent('DBEditB') = nil);
  { Only one TDataSource: nothing of R is generated. }
  AssertTrue(FForm.FindComponent('DataSource1') <> nil);
  AssertTrue(FForm.FindComponent('DataSource2') = nil);
end;

procedure TGeneratorTests.ReadOnlyFields;
var
  Q: TFEQueryConfig;
begin
  FModel.Mode := cmStandard;
  AddDataset('Q', ['A', 'B', 'C']);
  Q := FModel.GetQuery(0);
  Q.Fields[0].ReadOnly := True;
  Q.Fields[1].ReadOnly := True;
  Q.Fields[1].ComponentClass := 'TCheckBox';
  FModel.SetQuery(0, Q);
  AssertTrue(FGen.Execute(FModel));
  AssertTrue(TEdit(FForm.FindComponent('EditA')).ReadOnly);
  AssertTrue(TEdit(FForm.FindComponent('EditA')).Enabled);
  AssertFalse('has no ReadOnly', TCheckBox(FForm.FindComponent('CheckBoxB')).Enabled);
  AssertFalse(TEdit(FForm.FindComponent('EditC')).ReadOnly);
end;

procedure TGeneratorTests.DecimalsOfSpinEdit;
var
  Q: TFEQueryConfig;
begin
  FModel.Mode := cmStandard;
  AddDataset('Q', ['A', 'B']);
  Q := FModel.GetQuery(0);
  Q.Fields[0].ComponentClass  := 'TFloatSpinEdit';
  Q.Fields[0].Source.Decimals := 4;
  Q.Fields[1].ComponentClass  := 'TFloatSpinEdit';
  FModel.SetQuery(0, Q);
  AssertTrue(FGen.Execute(FModel));
  AssertEquals(4, TFloatSpinEdit(FForm.FindComponent('FloatSpinEditA')).DecimalPlaces);
  AssertEquals(2, TFloatSpinEdit(FForm.FindComponent('FloatSpinEditB')).DecimalPlaces);
end;

procedure TGeneratorTests.CheckBoxValues;
var
  Q: TFEQueryConfig;
  Box: TDBCheckBox;
begin
  AddDataset('Q', ['A', 'B', 'C']);
  Q := FModel.GetQuery(0);
  Q.Fields[0].ComponentClass := 'TDBCheckBox';
  Q.Fields[1].ComponentClass := 'TDBRadioGroup';
  Q.Fields[1].CheckValues    := '1;0';
  Q.Fields[2].ComponentClass := 'TDBCheckBox';
  Q.Fields[2].FieldKind      := fkBoolean;
  FModel.SetQuery(0, Q);
  AssertTrue(FGen.Execute(FModel));
  Box := TDBCheckBox(FForm.FindComponent('DBCheckBoxA'));
  AssertEquals('S', Box.ValueChecked);
  AssertEquals('N', Box.ValueUnchecked);
  AssertEquals('1,0', TDBRadioGroup(FForm.FindComponent('DBRadioGroupB')).Values.CommaText);
  AssertTrue('a boolean keeps the default', TDBCheckBox(FForm.FindComponent(
    'DBCheckBoxC')).ValueChecked <> 'S');

  { With data. }
  FDataset.CreateDataset;
  FDataset.AppendRecord(['S', '0', '']);
  AssertTrue(Box.Checked);
  FDataset.Edit;
  FDataset.FieldByName('A').AsString := 'N';
  AssertFalse(Box.Checked);
end;

procedure TGeneratorTests.LookupList;
var
  Q: TFEQueryConfig;
  List: TBufDataset;
  Combo: TDBLookupComboBox;
begin
  List := TBufDataset.Create(FForm);
  List.Name := 'Cidades';
  List.FieldDefs.Add('ID', ftString, 30);
  List.FieldDefs.Add('NOME', ftString, 30);
  AddDataset('Q', ['CIDADE', 'BAIRRO']);
  Q := FModel.GetQuery(0);
  Q.Fields[0].ComponentClass := 'TDBLookupComboBox';
  Q.Fields[0].LookupDataset  := 'Cidades';
  Q.Fields[0].LookupKey      := 'ID';
  Q.Fields[0].LookupDisplay  := 'NOME';
  Q.Fields[1] := Q.Fields[0];
  Q.Fields[1].FieldName := 'BAIRRO';
  FModel.SetQuery(0, Q);
  AssertTrue(FGen.Execute(FModel));
  AssertEquals('', FGen.Messages.Text);
  Combo := TDBLookupComboBox(FForm.FindComponent('DBLookupComboBoxCIDADE'));
  AssertTrue(Combo.ListSource.DataSet = List);
  AssertTrue(Combo.DataSource.DataSet = FDataset);
  AssertEquals('ID/NOME', Combo.KeyField + '/' + Combo.ListField);
  AssertTrue('one source for both', TDBLookupComboBox(FForm.FindComponent(
    'DBLookupComboBoxBAIRRO')).ListSource = Combo.ListSource);
  AssertTrue(FForm.FindComponent('DataSource3') = nil);

  AssertTrue('Redo needs the list source first',
    Combo.ListSource.ComponentIndex < Combo.ComponentIndex);

  { With data: shows the name of the city. }
  List.CreateDataset;
  List.AppendRecord(['1', 'Natal']);
  List.AppendRecord(['2', 'Recife']);
  FDataset.CreateDataset;
  FDataset.AppendRecord(['2', '1']);
  Combo.HandleNeeded;
  AssertEquals('Natal,Recife', Combo.Items.CommaText);
  AssertEquals('Recife', Combo.Text);
end;

procedure TGeneratorTests.LookupWithoutList;
var
  Q: TFEQueryConfig;
begin
  AddDataset('Q', ['A', 'B']);
  Q := FModel.GetQuery(0);
  Q.Fields[0].ComponentClass := 'TDBLookupComboBox';
  Q.Fields[1].ComponentClass := 'TDBLookupComboBox';
  Q.Fields[1].Source.Origin  := foLookup;
  FModel.SetQuery(0, Q);
  AssertTrue(FGen.Execute(FModel));
  AssertTrue(Pos('DBLookupComboBoxA', FGen.Messages.Text) > 0);
  AssertTrue('brings its own list', Pos('DBLookupComboBoxB', FGen.Messages.Text) = 0);
end;

procedure TGeneratorTests.LookupListMissing;
var
  Q: TFEQueryConfig;
  Before: string;
begin
  AddDataset('Q', ['A']);
  Q := FModel.GetQuery(0);
  Q.Fields[0].ComponentClass := 'TDBLookupComboBox';
  Q.Fields[0].LookupDataset  := 'NaoExiste';
  FModel.SetQuery(0, Q);
  Before := Snapshot;
  AssertFalse(FGen.Execute(FModel));
  AssertEquals(Before, Snapshot);
  AssertTrue(Pos('NaoExiste', FGen.Messages.Text) > 0);
end;

function TGeneratorTests.Compare(const AMark: string): string;
var
  I: Integer;
begin
  TFEFormDiff.Compare(FForm, FModel);
  Result := '';
  for I := 0 to High(FModel.Changes) do
  begin
    Result := Result + FModel.Changes[I].Text + '|';
    if Pos(AMark, FModel.Changes[I].Text) > 0 then
      FModel.Changes[I].Selected := True;
  end;
end;

procedure TGeneratorTests.DiffOfFreshFormIsEmpty;
const
  DA: array[0..5] of string = ('TDBEdit', 'TDBMemo', 'TDBCheckBox',
    'TDBRadioGroup', 'TDBText', 'TDBImage');
  Std: array[0..5] of string = ('TEdit', 'TMemo', 'TCheckBox', 'TRadioGroup',
    'TFloatSpinEdit', 'TSpinEdit');
var
  Mode: TFEComponentMode;
  Q: TFEQueryConfig;
  I: Integer;
begin
  for Mode := Low(TFEComponentMode) to High(TFEComponentMode) do
  begin
    FModel.Mode := Mode;
    FModel.ClearQueries;
    AddDataset('Q', ['A', 'B', 'C', 'D', 'E', 'F']);
    Q := FModel.GetQuery(0);
    for I := 0 to 5 do
    begin
      if Mode = cmDataAware then
        Q.Fields[I].ComponentClass := DA[I]
      else
        Q.Fields[I].ComponentClass := Std[I];
      Q.Fields[I].ReadOnly := Odd(I);
      Q.Fields[I].Source.Decimals := 3;
    end;
    FModel.SetQuery(0, Q);
    AssertEquals('nothing on the form yet', '', Compare);
    AssertTrue(FGen.Execute(FModel));
    { The generator leaves the class of the control in the model. }
    AssertEquals('', Compare);
  end;
end;

procedure TGeneratorTests.DiffProperties;
var
  Q: TFEQueryConfig;
  E: TDBEdit;
  L: TLabel;
begin
  AddDataset('Q', ['A', 'B']);
  AssertTrue(FGen.Execute(FModel));
  E := TDBEdit(FForm.FindComponent('DBEditA'));
  L := TLabel(FForm.FindComponent('LabelA'));
  AssertEquals(30, E.MaxLength);

  Q := FModel.GetQuery(0);
  Q.Fields[0].LabelCaption := 'Novo';
  Q.Fields[0].ValidationRule.MaxLength := 80;
  Q.Fields[0].ReadOnly := True;
  FModel.SetQuery(0, Q);
  AssertEquals('Alterar LabelA: texto de "A" para "Novo"|' +
    'Alterar DBEditA: tamanho máximo de 30 para 80|' +
    'Alterar DBEditA: somente leitura de não para sim|', Compare);

  AssertTrue(FGen.Execute(FModel));
  AssertEquals('nothing selected', 0, FGen.ChangedCount);
  AssertEquals(30, E.MaxLength);
  AssertEquals('A', L.Caption);

  Compare('Alterar');
  AssertTrue(FGen.Execute(FModel));
  AssertEquals(3, FGen.ChangedCount);
  AssertEquals(0, FGen.CreatedCount);
  AssertEquals(80, E.MaxLength);
  AssertEquals('Novo', L.Caption);
  AssertTrue(E.ReadOnly);
  AssertEquals('', Compare);
end;

procedure TGeneratorTests.DiffRemovedField;
var
  Q: TFEQueryConfig;
  Other: TDBEdit;
begin
  AddDataset('Q', ['A', 'B', 'C']);
  AddDataset('R', ['B', 'X']);
  AssertTrue(FGen.Execute(FModel));
  Other := TDBEdit(FForm.FindComponent('DBEditB_2'));
  AssertTrue(Other <> nil);

  { B is gone from Q; C is only not wanted. }
  Q := FModel.GetQuery(0);
  Q.Fields[1] := Q.Fields[2];
  SetLength(Q.Fields, 2);
  Q.Fields[1].Excluded := True;
  FModel.SetQuery(0, Q);
  AssertEquals('Excluir DBEditB e LabelB: Q não tem mais o campo B|', Compare);
  AssertEquals('not selected', '', TFEFormDiff.Deletions(FModel));
  AssertTrue(FGen.Execute(FModel));
  AssertTrue(FForm.FindComponent('DBEditB') <> nil);

  Compare('Excluir');
  AssertTrue(TFEFormDiff.Deletions(FModel) <> '');
  AssertTrue(FGen.Execute(FModel));
  AssertEquals(1, FGen.ChangedCount);
  AssertTrue(FForm.FindComponent('DBEditB') = nil);
  AssertTrue(FForm.FindComponent('LabelB') = nil);
  AssertTrue(FForm.FindComponent('DBEditC') <> nil);
  AssertTrue('of the other dataset', FForm.FindComponent('DBEditB_2') = Other);
  AssertTrue(FForm.FindComponent('LabelB_2') <> nil);
end;

procedure TGeneratorTests.DiffRemovedStandard;
var
  Q: TFEQueryConfig;
begin
  FModel.Mode := cmStandard;
  Container(TEdit, 'EditX', 10, 350, 100, 23);   // of the user
  AddDataset('Q', ['A', 'B']);
  AssertTrue(FGen.Execute(FModel));
  AssertEquals('Q/B', FModel.ControlOwners.Values['EditB']);
  Q := FModel.GetQuery(0);
  SetLength(Q.Fields, 1);
  FModel.SetQuery(0, Q);
  AssertEquals('Excluir EditB e LabelB: Q não tem mais o campo B|', Compare('Excluir'));
  AssertTrue(FGen.Execute(FModel));
  AssertTrue(FForm.FindComponent('EditB') = nil);
  AssertEquals('forgotten', '', FModel.ControlOwners.Values['EditB']);
  AssertTrue(FForm.FindComponent('EditX') <> nil);
end;

procedure TGeneratorTests.DiffReplace;
var
  Q: TFEQueryConfig;
  Old: TDBEdit;
  R: TRect;
  Box: TDBCheckBox;
  Memo: TDBMemo;
  P: TWinControl;
begin
  P := Container(TPanel, 'Fundo', 0, 0, 600, 380);
  FModel.TargetContainer := 'Fundo';
  AddDataset('Q', ['A', 'B', 'C']);
  AssertTrue(FGen.Execute(FModel));
  Old := TDBEdit(FForm.FindComponent('DBEditA'));
  R   := Old.BoundsRect;

  Q := FModel.GetQuery(0);
  Q.Fields[0].ComponentClass := 'TDBCheckBox';
  Q.Fields[0].LabelCaption   := 'Ativo';
  Q.Fields[1].ComponentClass := 'TDBMemo';
  FModel.SetQuery(0, Q);
  AssertEquals('Trocar DBEditA (TDBEdit) por TDBCheckBox e excluir LabelA|' +
    'Trocar DBEditB (TDBEdit) por TDBMemo|', Compare('Trocar'));
  AssertTrue(FGen.Execute(FModel));
  AssertEquals(2, FGen.ChangedCount);
  AssertEquals(0, FGen.CreatedCount);
  Box := TDBCheckBox(FForm.FindComponent('DBCheckBoxA'));
  AssertTrue(FForm.FindComponent('DBEditA') = nil);
  AssertTrue(FForm.FindComponent('LabelA') = nil);
  AssertTrue(Box.Parent = P);
  AssertEquals(R.Left, Box.Left);
  AssertEquals(R.Top, Box.Top);
  AssertEquals('Ativo', Box.Caption);
  AssertEquals('A', Box.DataField);
  AssertTrue(Box.DataSource <> nil);
  AssertEquals('S', Box.ValueChecked);
  Memo := TDBMemo(FForm.FindComponent('DBMemoB'));
  AssertTrue('the label follows', TLabel(FForm.FindComponent('LabelB')).FocusControl = Memo);
  AssertTrue('says that it is low', Pos('DBMemoB', FGen.Messages.Text) > 0);
  AssertEquals('', Compare);
end;

procedure TGeneratorTests.DiffReplaceFailureUndoes;
var
  Q: TFEQueryConfig;
  Before: string;
begin
  AddDataset('Q', ['A', 'B']);
  AssertTrue(FGen.Execute(FModel));
  Q := FModel.GetQuery(0);
  Q.Fields[0].ComponentClass := 'TDBMemo';
  Q.Fields[1].ComponentClass := 'TDBMemo';
  FModel.SetQuery(0, Q);
  Compare('Trocar');
  Before := Snapshot;
  FEditor.Created := 0;
  FEditor.FailAt  := 2;
  AssertFalse(FGen.Execute(FModel));
  AssertEquals(Before, Snapshot);
  AssertEquals('the choice is not lost', 'TDBMemo',
    FModel.GetQuery(0).Fields[1].ComponentClass);
  FEditor.FailAt := 0;
  AssertTrue('works afterwards', FGen.Execute(FModel));
  AssertTrue(FForm.FindComponent('DBMemoB') <> nil);
  AssertTrue(FForm.FindComponent('DBEditB') = nil);

  { A component that is not installed. }
  Q := FModel.GetQuery(0);
  Q.Fields[0].ComponentClass := 'TNaoExiste';
  FModel.SetQuery(0, Q);
  Compare('TNaoExiste');
  Before := Snapshot;
  AssertFalse(FGen.Execute(FModel));
  AssertEquals(Before, Snapshot);
end;

procedure TGeneratorTests.DiffKeepsSelection;
var
  Q: TFEQueryConfig;
begin
  AddDataset('Q', ['A', 'B']);
  AssertTrue(FGen.Execute(FModel));
  Q := FModel.GetQuery(0);
  Q.Fields[0].LabelCaption := 'X';
  Q.Fields[1].LabelCaption := 'Y';
  FModel.SetQuery(0, Q);
  Compare('"Y"');
  Compare;
  AssertFalse(FModel.Changes[0].Selected);
  AssertTrue(FModel.Changes[1].Selected);
  { Another value is another decision. }
  Q.Fields[1].LabelCaption := 'Z';
  FModel.SetQuery(0, Q);
  Compare;
  AssertFalse(FModel.Changes[1].Selected);
end;

procedure TGeneratorTests.AdoptsExistingClass;
var
  Q: TFEQueryConfig;

  procedure Reenter;
  begin
    FModel.RefreshSuggestions;
    TFEFormDiff.AdoptClasses(FForm, FModel);
  end;

begin
  AddDataset('Q', ['A', 'B', 'C']);
  Q := FModel.GetQuery(0);
  Q.Fields[0].ComponentClass := 'TDBMemo';
  Q.Fields[1].ComponentClass := 'TDBComboBox';
  FModel.SetQuery(0, Q);
  AssertTrue(FGen.Execute(FModel));

  { The wizard is opened again. }
  FModel.ClearQueries;
  AddDataset('Q', ['A', 'B', 'C']);
  Q := FModel.GetQuery(0);
  Q.Fields[1].ComponentClass := 'TDBText';   // e.g. from a file
  Q.Fields[1].UserOverridden := True;
  FModel.SetQuery(0, Q);
  Reenter;
  Q := FModel.GetQuery(0);
  AssertEquals('TDBMemo', Q.Fields[0].ComponentClass);
  AssertEquals('TDBEdit', Q.Fields[0].SuggestedClass);
  AssertEquals('TDBText', Q.Fields[1].ComponentClass);
  AssertEquals('Trocar DBComboBoxB (TDBComboBox) por TDBText|', Compare);

  { Choosing the suggestion is a choice too, and lasts. }
  Q.Fields[0].ComponentClass := 'TDBEdit';
  Q.Fields[0].UserOverridden := False;
  FModel.SetQuery(0, Q);
  Reenter;
  AssertEquals('TDBEdit', FModel.GetQuery(0).Fields[0].ComponentClass);
  AssertTrue(Pos('Trocar DBMemoA (TDBMemo) por TDBEdit|', Compare) > 0);
end;

procedure TGeneratorTests.LongLabelsStayInTheirColumn;
var
  Q: TFEQueryConfig;
  I, Size: Integer;
begin
  for Size := 0 to 1 do
  begin
    if Size = 1 then
    begin
      FForm.Font.Size := 14;
      for I := FForm.ComponentCount - 1 downto 0 do
        if FForm.Components[I] is TControl then FForm.Components[I].Free;
      FModel.ClearQueries;
    end;
    AddDataset('Q', ['A', 'B', 'C', 'D']);
    Q := FModel.GetQuery(0);
    Q.Fields[0].LabelCaption := 'Percentual de desconto concedido ao cliente ' +
      'na última venda do período';
    Q.Fields[1].LabelCaption := 'Observação';
    Q.Fields[2].LabelCaption := StringOfChar('W', 60);
    FModel.ColumnCount := 3;
    FModel.SetQuery(0, Q);
    AssertTrue(FGen.Execute(FModel));
    CheckNothingCovered;
    AssertTrue(TLabel(FForm.FindComponent('LabelA')).WordWrap);
    AssertTrue('a short one is an ordinary label',
      TLabel(FForm.FindComponent('LabelB')).AutoSize);
  end;
end;

procedure TGeneratorTests.LongCheckBoxIsCut;
var
  Q: TFEQueryConfig;
begin
  AddDataset('Q', ['A', 'B', 'C']);
  Q := FModel.GetQuery(0);
  Q.Fields[0].ComponentClass := 'TDBCheckBox';
  Q.Fields[0].LabelCaption := 'Cliente autorizado a comprar a prazo sem entrada';
  Q.Fields[1].ComponentClass := 'TDBCheckBox';
  Q.Fields[1].LabelCaption := 'Ativo';
  FModel.ColumnCount := 3;
  FModel.SetQuery(0, Q);
  AssertTrue(FGen.Execute(FModel));
  CheckNothingCovered;
  AssertTrue(Pos('DBCheckBoxA', FGen.Messages.Text) > 0);
  AssertTrue(Pos('DBCheckBoxB', FGen.Messages.Text) = 0);
end;

initialization
  RegisterTest(TFormExpertTests);
  RegisterTest(TGeneratorTests);

end.
