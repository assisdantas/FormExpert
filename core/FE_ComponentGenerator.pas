unit FE_ComponentGenerator;

{$mode objfpc}{$H+}

{ Creates the components of a TFEWizardModel on the form being designed.

  FormEditingHook.CreateComponent only creates the instance. To make it part of
  the project the generator also has to
    - call GlobalDesignHook.PersistentAdded, which makes the IDE declare the
      variable in the form class and complete the uses clause;
    - call AddUndoAction for every top-level component;
    - call Designer.Modified, or the form is not saved.
  This happens after the last component was created. Until then an error undoes
  everything, and neither the form nor its source has changed. }

interface

uses
  Classes, Controls, Forms, CodeCache, FE_Types, FE_WizardModel, FE_LayoutEngine;

type
  { The binding of a reused control before it was changed. }
  TFEOldBinding = record
    Control:    TComponent;
    DataSource: TObject;
    DataField:  string;
  end;

  TFEComponentGenerator = class
  private
    FModel:    TFEWizardModel;
    FDesigner: TIDesigner;
    FRoot:     TWinControl;
    FAdded:    TFPList;      // every created component, in creation order
    FTopLevel: TFPList;      // created on something that existed; one undo step each
    FRebound:  array of TFEOldBinding;
    FMessages: TStringList;
    FCreated:  Integer;
    FReused:   Integer;
    FChanged:  Integer;
    FUndoOpen: Boolean;      // a later undo action joins the group of this run

    function  Scale(AValue: Integer): Integer;
    function  MakeComponent(AParent: TComponent; const AClassName: string;
      X, Y, W, H: Integer): TComponent;
    procedure Rename(AComp: TComponent; const ABaseName: string);
    { The name of the TDataSource of that dataset, created if there is none.
      AIndex keeps the icons of new ones apart. }
    function  DataSourceFor(const ADataset: string; AIndex: Integer): string;
    procedure PrepareDataSources;
    procedure RebindReused;
    procedure Rollback;
    procedure RegisterCreated;
    procedure AddUndoSteps;
    procedure SaveControlOwners;
    function  FindBadReplacements: string;
    procedure CreateReplacements;
    procedure ApplyProperties;
    procedure DeleteOldControls;
    procedure DeleteComponents(AList: TFPList);
    { Runs AStep; an error is reported and does not stop the generation. }
    procedure TryStep(AStep: TThreadMethod; const AWhat: string);
    procedure GeneratePlan(const APlan: TFELayoutPlan;
      const AArea: TFETargetArea);
    procedure GeneratePage(const APage: TFELayoutPage; AParent: TWinControl;
      ALeft, ATop, AWidth, AHeight: Integer);
    procedure CreateField(const AItem: TFELayoutItem; AParent: TWinControl;
      ADX, ADY: Integer);
    procedure SetupControl(ACtrl: TComponent; const AQConf: TFEQueryConfig;
      const AMapping: TFEFieldMapping);
    procedure BindControl(ACtrl: TComponent; const AQConf: TFEQueryConfig;
      const AMapping: TFEFieldMapping);
    { Before the control is created: the designer repeats the creation (Redo) in
      the same order, and the control needs its list source then. }
    procedure PrepareLookup(const AMapping: TFEFieldMapping);
    procedure BindLookup(ACtrl: TComponent; const AMapping: TFEFieldMapping);
    procedure AddDataModulesToUses;
    function  FormBuffer: TCodeBuffer;
    procedure CreateEventStubs;
    procedure CreateValidation;
  public
    constructor Create(ADesigner: TIDesigner);
    destructor Destroy; override;

    { Fills AModel.ControlOwners from the project. }
    class procedure LoadControlOwners(ADesigner: TIDesigner;
      AModel: TFEWizardModel);
    { Fields whose component is not installed or not visual, as a message for the
      user, or ''. }
    class function FindBadClasses(ARoot: TComponent;
      AModel: TFEWizardModel): string;
    { Chooses the containers. Returns why the fields do not fit, or ''. }
    class function FindNoRoom(ARoot: TComponent; AModel: TFEWizardModel): string;

    { Returns False if nothing was done; see Messages. }
    function Execute(AModel: TFEWizardModel): Boolean;

    property Messages: TStringList read FMessages;   // warnings for the user
    property CreatedCount: Integer read FCreated;    // fields, not components
    property ReusedCount: Integer read FReused;
    property ChangedCount: Integer read FChanged;    // of AModel.Changes
  end;

implementation

uses
  SysUtils, Math, LCLType, StdCtrls, ExtCtrls, ComCtrls,
  DBCtrls, Spin, DateTimePicker, DBDateTimePicker, DB,
  TypInfo, CodeToolManager,
  FormEditingIntf, LazIDEIntf, PropEdits, ComponentEditors, ComponentReg,
  ProjectIntf,
  FE_FieldMapper, FE_SuggestionRules, FE_QueryInspector, FE_ReuseDetector, FE_SourceWriter,
  FE_TargetFinder, FE_FormDiff,
  FE_ValidationBuilder;

const
  KnownClasses: array[0..25] of TComponentClass = (
    TLabel, TEdit, TMemo, TCheckBox, TComboBox, TListBox, TGroupBox,
    TScrollBox, TPanel, TImage, TRadioGroup, TPageControl, TSpinEdit,
    TFloatSpinEdit, TDateTimePicker, TDBEdit, TDBMemo, TDBCheckBox,
    TDBComboBox, TDBListBox, TDBText, TDBImage, TDBDateTimePicker,
    TDBRadioGroup, TDBLookupComboBox, TDataSource);

  CUSTOM_DATA_KEY  = 'FormExpert';
  METHODS_DATA_KEY = 'FormExpertMethods';

function ResolveComponentClass(const AClassName: string): TComponentClass;
var
  I: Integer;
  Reg: TRegisteredComponent;
begin
  for I := 0 to High(KnownClasses) do
    if SameText(KnownClasses[I].ClassName, AClassName) then
      Exit(KnownClasses[I]);
  { Anything else installed in the component palette. }
  Result := nil;
  if IDEComponentPalette <> nil then
  begin
    Reg := IDEComponentPalette.FindRegComponent(AClassName);
    if Reg <> nil then Result := Reg.ComponentClass;
  end;
end;

{ ---- TFEComponentGenerator ---- }

constructor TFEComponentGenerator.Create(ADesigner: TIDesigner);
begin
  inherited Create;
  FDesigner := ADesigner;
  FAdded    := TFPList.Create;
  FTopLevel := TFPList.Create;
  FMessages := TStringList.Create;
end;

destructor TFEComponentGenerator.Destroy;
begin
  FMessages.Free;
  FTopLevel.Free;
  FAdded.Free;
  inherited Destroy;
end;

class function TFEComponentGenerator.FindBadClasses(ARoot: TComponent;
  AModel: TFEWizardModel): string;
var
  QI, FI: Integer;
  FM: TFEFieldMapping;
  CC: TComponentClass;
begin
  Result := '';
  TFEReuseDetector.Detect(ARoot, AModel);
  for QI := 0 to AModel.QueryCount - 1 do
    for FI := 0 to High(AModel.GetQuery(QI).Fields) do
    begin
      FM := AModel.GetQuery(QI).Fields[FI];
      if FM.Excluded or (FM.ExistingComponentName <> '') then Continue;
      CC := ResolveComponentClass(FM.ComponentClass);
      if (CC = nil) or not CC.InheritsFrom(TControl) then
        Result := Result + LineEnding + Format('  %s: %s',
          [FM.FieldName, FM.ComponentClass]);
    end;
  if Result <> '' then
    Result := 'Estes campos usam um componente que não está instalado na IDE ' +
      'ou não é visual:' + Result;
end;

class function TFEComponentGenerator.FindNoRoom(ARoot: TComponent;
  AModel: TFEWizardModel): string;
var
  I: Integer;
begin
  Result := '';
  TFETargetFinder.Assign(ARoot, AModel);
  for I := 0 to High(AModel.Areas) do
    if AModel.Areas[I].HasFields and not AModel.Areas[I].HasRoom then
      Exit(Format('Não há área livre para os campos novos em "%s". Aumente a ' +
        'altura dele, mova o que ocupa o espaço ou escolha outro lugar no passo 4.',
        [AModel.Areas[I].Path]));
end;

{ The project file of the form, or nil. }
function FormProjectFile(ADesigner: TIDesigner): TLazProjectFile;
begin
  Result := nil;
  if LazarusIDE <> nil then
    Result := LazarusIDE.GetProjectFileWithDesigner(ADesigner);
end;

class procedure TFEComponentGenerator.LoadControlOwners(ADesigner: TIDesigner;
  AModel: TFEWizardModel);
var
  ProjFile: TLazProjectFile;
begin
  AModel.ControlOwners.Clear;
  ProjFile := FormProjectFile(ADesigner);
  if ProjFile <> nil then
    AModel.ControlOwners.CommaText := ProjFile.CustomData[CUSTOM_DATA_KEY];
end;

function TFEComponentGenerator.Scale(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, TFETargetFinder.RootPPI(FRoot), 96);
end;

function TFEComponentGenerator.MakeComponent(AParent: TComponent;
  const AClassName: string; X, Y, W, H: Integer): TComponent;
var
  CC: TComponentClass;
begin
  CC := ResolveComponentClass(AClassName);
  if CC = nil then
    raise Exception.CreateFmt('A classe %s não está instalada na IDE.', [AClassName]);
  Result := FormEditingHook.CreateComponent(AParent, CC,
    TFEFieldMapper.ComponentUnitName(CC.ClassName),
    Scale(X), Scale(Y), Scale(W), Scale(H), False);
  if Result = nil then
    raise Exception.CreateFmt('A IDE não conseguiu criar um %s.', [AClassName]);
  FAdded.Add(Result);
  if FAdded.IndexOf(AParent) < 0 then FTopLevel.Add(Result);
end;

procedure TFEComponentGenerator.Rename(AComp: TComponent; const ABaseName: string);
var
  NewName: string;
  N: Integer;
begin
  NewName := ABaseName;
  N := 1;
  while (FRoot.FindComponent(NewName) <> nil) and
        (FRoot.FindComponent(NewName) <> AComp) do
  begin
    Inc(N);
    NewName := ABaseName + '_' + IntToStr(N);
  end;
  { Via '': the designer would otherwise look for the old name in the source,
    where the new component is not declared yet. }
  AComp.Name := '';
  AComp.Name := NewName;
end;

function TFEComponentGenerator.Execute(AModel: TFEWizardModel): Boolean;
var
  Problem: string;
  I: Integer;
  Before: TFEQueryConfigs;
begin
  Result   := False;
  FModel   := AModel;
  FCreated := 0;
  FReused  := 0;
  FChanged := 0;
  FUndoOpen := False;
  FRebound := nil;
  FAdded.Clear;
  FTopLevel.Clear;
  FMessages.Clear;

  if (FDesigner = nil) or not (FDesigner.LookupRoot is TWinControl) then
  begin
    FMessages.Add('Nenhum formulário ou frame ativo no designer.');
    Exit;
  end;
  FRoot := TWinControl(FDesigner.LookupRoot);

  Problem := FindBadClasses(FRoot, FModel);
  if Problem = '' then
    Problem := FindBadReplacements;
  if Problem = '' then
    Problem := FindNoRoom(FRoot, FModel);
  if Problem <> '' then
  begin
    FMessages.Add(Problem);
    Exit;
  end;

  { What the steps below write into the model must not survive an error. }
  Before := nil;
  SetLength(Before, FModel.QueryCount);
  for I := 0 to High(Before) do
  begin
    Before[I]        := FModel.GetQuery(I);
    Before[I].Fields := Copy(Before[I].Fields);
  end;

  try
    if FModel.Mode = cmDataAware then
      PrepareDataSources;
    RebindReused;
    for I := 0 to High(FModel.Areas) do
      if FModel.Areas[I].HasFields then
      begin
        FModel.SelectArea(I);
        GeneratePlan(TFELayoutEngine.BuildPlan(FModel), FModel.Areas[I]);
      end;
    CreateReplacements;
  except
    on E: Exception do
    begin
      Rollback;
      for I := 0 to High(Before) do
        FModel.SetQuery(I, Before[I]);
      FMessages.Clear;
      FMessages.Insert(0, 'Nada foi gerado, e o formulário continua como estava.' +
        LineEnding + 'Motivo: ' + E.Message);
      Exit;
    end;
  end;

  { From here on the form is complete. A failure below only costs that step. }
  RegisterCreated;
  if FModel.Mode = cmDataAware then
    TryStep(@AddDataModulesToUses, 'incluir a unit do DataModule no uses');
  if FModel.GenerateEventStubs then
    TryStep(@CreateEventStubs, 'criar os eventos');
  { The undo steps store a snapshot, so they come after all properties. }
  TryStep(@AddUndoSteps, 'registrar a geração no Desfazer');
  TryStep(@ApplyProperties, 'alterar os controles existentes');
  TryStep(@DeleteOldControls, 'excluir os controles');
  if FModel.Mode = cmStandard then
    TryStep(@SaveControlOwners, 'registrar a origem dos controles no projeto');
  if FModel.GenerateValidation then
    TryStep(@CreateValidation, 'gerar a validação');

  FDesigner.Modified;
  GlobalDesignHook.RefreshPropertyValues;
  Result := (FCreated > 0) or (FReused > 0) or (FChanged > 0);
end;

procedure TFEComponentGenerator.TryStep(AStep: TThreadMethod; const AWhat: string);
begin
  try
    AStep();
  except
    on E: Exception do
      FMessages.Add(Format('Não foi possível %s: %s', [AWhat, E.Message]));
  end;
end;

{ Only valid before RegisterCreated. }
procedure TFEComponentGenerator.Rollback;
var
  I: Integer;
begin
  { Backwards: children before their parents. }
  for I := FAdded.Count - 1 downto 0 do
    TComponent(FAdded[I]).Free;
  FAdded.Clear;
  FTopLevel.Clear;
  for I := High(FRebound) downto 0 do
    with FRebound[I] do
    begin
      SetObjectProp(Control, 'DataSource', DataSource);
      SetStrProp(Control, 'DataField', DataField);
    end;
  FRebound := nil;
  FCreated := 0;
  FReused  := 0;
end;

procedure TFEComponentGenerator.RegisterCreated;
var
  I: Integer;
begin
  for I := 0 to FAdded.Count - 1 do
    try
      GlobalDesignHook.PersistentAdded(TComponent(FAdded[I]), False);
    except
      on E: Exception do
        FMessages.Add(Format('A IDE não registrou %s: %s',
          [TComponent(FAdded[I]).Name, E.Message]));
    end;
  FDesigner.Modified;
end;

procedure TFEComponentGenerator.AddUndoSteps;
var
  I: Integer;
  CompDesigner: TComponentEditorDesigner;
begin
  if not (FDesigner is TComponentEditorDesigner) then Exit;
  CompDesigner := TComponentEditorDesigner(FDesigner);
  for I := 0 to FTopLevel.Count - 1 do
    CompDesigner.AddUndoAction(TComponent(FTopLevel[I]), uopAdd, I = 0,
      'Name', '', TComponent(FTopLevel[I]).Name);
  { The designer can only undo simple properties. Without its DataField a control
    is unbound again; the DataSource goes away with the created one. }
  for I := 0 to High(FRebound) do
    if FRebound[I].DataField <> GetStrProp(FRebound[I].Control, 'DataField') then
      CompDesigner.AddUndoAction(FRebound[I].Control, uopChange,
        (I = 0) and (FTopLevel.Count = 0), 'DataField', FRebound[I].DataField,
        GetStrProp(FRebound[I].Control, 'DataField'));
  FUndoOpen := (FTopLevel.Count > 0) or (Length(FRebound) > 0);
end;

function TFEComponentGenerator.FindBadReplacements: string;
var
  I: Integer;
  CC: TComponentClass;
begin
  Result := '';
  for I := 0 to High(FModel.Changes) do
    with FModel.Changes[I] do
      if Selected and (Kind = ckReplace) then
      begin
        CC := ResolveComponentClass(NewValue);
        if (CC = nil) or not CC.InheritsFrom(TControl) then
          Exit(Format('%s: o componente não está instalado na IDE ou não é visual.',
            [Text]));
      end;
end;

{ The new control takes the place of the old one, which DeleteOldControls
  removes once nothing can fail any more. }
procedure TFEComponentGenerator.CreateReplacements;
var
  I: Integer;
  QConf: TFEQueryConfig;
  FM: TFEFieldMapping;
  Old, Ctrl: TControl;
begin
  for I := 0 to High(FModel.Changes) do
  begin
    if not FModel.Changes[I].Selected or (FModel.Changes[I].Kind <> ckReplace) then
      Continue;
    Old := TControl(FRoot.FindComponent(FModel.Changes[I].ControlName));
    if Old = nil then Continue;
    QConf := FModel.GetQuery(FModel.Changes[I].QueryIndex);
    FM    := QConf.Fields[FModel.Changes[I].FieldIndex];
    FM.ComponentClass := FModel.Changes[I].NewValue;

    PrepareLookup(FM);
    Ctrl := TControl(MakeComponent(Old.Parent, FM.ComponentClass, 0, 0,
      FE_CTRL_W, TFELayoutEngine.ControlHeight(FM)));
    if Ctrl.Height > Old.Height + Scale(8) then
      FMessages.Add(Format('%s ficou no lugar de %s, que é mais baixo. Aumente a ' +
        'altura se precisar.', [TFEReuseDetector.ControlName(Ctrl.ClassName,
        FM.FieldName), Old.Name]));
    Ctrl.Anchors := Old.Anchors;
    Ctrl.SetBounds(Old.Left, Old.Top, Old.Width, Old.Height);
    Ctrl.Align := Old.Align;
    if (Ctrl is TWinControl) and (Old is TWinControl) then
      TWinControl(Ctrl).TabOrder := TWinControl(Old).TabOrder;
    Rename(Ctrl, TFEReuseDetector.ControlName(Ctrl.ClassName, FM.FieldName));
    SetupControl(Ctrl, QConf, FM);
    if FModel.Mode = cmDataAware then
    begin
      BindControl(Ctrl, QConf, FM);
      BindLookup(Ctrl, FM);
    end;

    FM.GeneratedName := Ctrl.Name;
    QConf.Fields[FModel.Changes[I].FieldIndex] := FM;
    FModel.SetQuery(FModel.Changes[I].QueryIndex, QConf);
  end;
end;

procedure TFEComponentGenerator.ApplyProperties;
var
  I: Integer;
  C: TComponent;
  Old: string;
begin
  for I := 0 to High(FModel.Changes) do
  begin
    if not FModel.Changes[I].Selected or (FModel.Changes[I].Kind <> ckProperty) then
      Continue;
    C := FRoot.FindComponent(FModel.Changes[I].ControlName);
    if C = nil then Continue;
    with FModel.Changes[I] do
    begin
      if Prop = 'Caption' then
      begin
        Old := GetStrProp(C, Prop);
        SetStrProp(C, Prop, NewValue);
      end
      else if Prop = 'ReadOnly' then
      begin
        Old := BoolToStr(GetOrdProp(C, Prop) <> 0, True);
        SetOrdProp(C, Prop, Ord(StrToBool(NewValue)));
      end
      else
      begin
        Old := IntToStr(GetOrdProp(C, Prop));
        SetOrdProp(C, Prop, StrToInt(NewValue));
      end;
      if FDesigner is TComponentEditorDesigner then
        TComponentEditorDesigner(FDesigner).AddUndoAction(C, uopChange,
          not FUndoOpen, Prop, Old, NewValue);
    end;
    FUndoOpen := True;
    Inc(FChanged);
  end;
end;

procedure TFEComponentGenerator.DeleteOldControls;
var
  Doomed: TFPList;
  Names: TStringList;
  I: Integer;
  C, L: TComponent;
  FM: TFEFieldMapping;
begin
  Doomed := TFPList.Create;
  Names  := TStringList.Create;
  try
    for I := 0 to High(FModel.Changes) do
      with FModel.Changes[I] do
      begin
        if not Selected or not (Kind in [ckDelete, ckReplace]) then Continue;
        C := FRoot.FindComponent(ControlName);
        if C = nil then Continue;
        if Kind = ckReplace then
        begin
          FM := FModel.GetQuery(QueryIndex).Fields[FieldIndex];
          L  := TFEFormDiff.LabelOf(FRoot, C, FM.FieldName);
          if (L <> nil) and (LabelName = '') and
             (FRoot.FindComponent(FM.GeneratedName) is TWinControl) then
            TLabel(L).FocusControl :=
              TWinControl(FRoot.FindComponent(FM.GeneratedName));
        end;
        Doomed.Add(C);
        L := nil;
        if LabelName <> '' then L := FRoot.FindComponent(LabelName);
        if L <> nil then Doomed.Add(L);
        Names.Add(ControlName);
      end;
    if Doomed.Count = 0 then Exit;
    DeleteComponents(Doomed);
    for I := 0 to Names.Count - 1 do
      if FRoot.FindComponent(Names[I]) = nil then
        Inc(FChanged)
      else
        FMessages.Add(Format('%s não foi excluído.', [Names[I]]));
  finally
    Names.Free;
    Doomed.Free;
  end;
end;

{ Through the hook: the IDE then also removes the variables from the form class.
  The undo steps are ours, so that one Undo brings back the whole run. }
procedure TFEComponentGenerator.DeleteComponents(AList: TFPList);
var
  I: Integer;
  P: TPersistent;
begin
  GlobalDesignHook.SelectOnlyThis(FRoot);
  if FDesigner is TComponentEditorDesigner then
    for I := 0 to AList.Count - 1 do
    begin
      TComponentEditorDesigner(FDesigner).AddUndoAction(TComponent(AList[I]),
        uopDelete, not FUndoOpen, 'Name', TComponent(AList[I]).Name, '');
      FUndoOpen := True;
    end;
  for I := 0 to AList.Count - 1 do
  begin
    P := TComponent(AList[I]);
    GlobalDesignHook.DeletePersistent(P);
  end;
end;

procedure TFEComponentGenerator.SaveControlOwners;
var
  QI, FI, I: Integer;
  QConf: TFEQueryConfig;
  Owners: TStringList;
  ProjFile: TLazProjectFile;
begin
  Owners := FModel.ControlOwners;
  for QI := 0 to FModel.QueryCount - 1 do
  begin
    QConf := FModel.GetQuery(QI);
    for FI := 0 to High(QConf.Fields) do
      if QConf.Fields[FI].GeneratedName <> '' then
        Owners.Values[QConf.Fields[FI].GeneratedName] := TFEReuseDetector.OwnerId(
          QConf.QueryComponentName, QConf.Fields[FI].FieldName);
  end;
  for I := Owners.Count - 1 downto 0 do
    if FRoot.FindComponent(Owners.Names[I]) = nil then
      Owners.Delete(I);

  ProjFile := FormProjectFile(FDesigner);
  if (ProjFile = nil) or
     (ProjFile.CustomData[CUSTOM_DATA_KEY] = Owners.CommaText) then Exit;
  ProjFile.CustomData[CUSTOM_DATA_KEY] := Owners.CommaText;
  LazarusIDE.ActiveProject.Modified := True;
end;

function TFEComponentGenerator.DataSourceFor(const ADataset: string;
  AIndex: Integer): string;
var
  DatasetComp, DSComp: TComponent;
begin
  DatasetComp := TFEQueryInspector.FindByPath(FRoot, FModel.DataModules, ADataset);
  if not (DatasetComp is TDataSet) then
    raise Exception.CreateFmt('Dataset %s não encontrado.', [ADataset]);

  Result := TFEQueryInspector.FindDataSourceName(FRoot, TDataSet(DatasetComp));
  if Result <> '' then Exit;
  DSComp := MakeComponent(FRoot, 'TDataSource', 0, 0, 0, 0);
  if DatasetComp.Owner = FRoot then
    { Next to the dataset. }
    DSComp.DesignInfo := LeftTopToDesignInfo(
      SmallInt(LongRec(DatasetComp.DesignInfo).Lo) + Scale(56),
      SmallInt(LongRec(DatasetComp.DesignInfo).Hi))
  else
    DSComp.DesignInfo := LeftTopToDesignInfo(
      Scale(FE_MARGIN + AIndex * 56), Scale(FE_MARGIN));
  TDataSource(DSComp).DataSet := TDataSet(DatasetComp);
  Result := DSComp.Name;
end;

procedure TFEComponentGenerator.PrepareDataSources;
var
  QI: Integer;
  QConf: TFEQueryConfig;
begin
  for QI := 0 to FModel.QueryCount - 1 do
  begin
    if FModel.WantedCount(QI) = 0 then Continue;
    QConf := FModel.GetQuery(QI);
    QConf.DataSourceName := DataSourceFor(QConf.QueryComponentName, QI);
    FModel.SetQuery(QI, QConf);
  end;
end;

procedure TFEComponentGenerator.RebindReused;
var
  QI, FI: Integer;
  QConf: TFEQueryConfig;
  Ctrl: TComponent;
begin
  for QI := 0 to FModel.QueryCount - 1 do
  begin
    QConf := FModel.GetQuery(QI);
    for FI := 0 to High(QConf.Fields) do
    begin
      QConf.Fields[FI].GeneratedName := '';
      if QConf.Fields[FI].Excluded or
         (QConf.Fields[FI].ExistingComponentName = '') then Continue;
      Ctrl := FRoot.FindComponent(QConf.Fields[FI].ExistingComponentName);
      if Ctrl = nil then Continue;
      QConf.Fields[FI].GeneratedName := Ctrl.Name;
      { The rules must be checked against what is really on the form. }
      QConf.Fields[FI].ComponentClass := Ctrl.ClassName;
      if QConf.Fields[FI].Rebinds then
      begin
        SetLength(FRebound, Length(FRebound) + 1);
        FRebound[High(FRebound)].Control    := Ctrl;
        FRebound[High(FRebound)].DataSource := GetObjectProp(Ctrl, 'DataSource');
        FRebound[High(FRebound)].DataField  := GetStrProp(Ctrl, 'DataField');
        BindControl(Ctrl, QConf, QConf.Fields[FI]);
        FMessages.Add(Format('%s foi ligado de novo ao campo %s de %s.',
          [Ctrl.Name, QConf.Fields[FI].FieldName, QConf.QueryComponentName]));
      end;
      Inc(FReused);
    end;
    FModel.SetQuery(QI, QConf);
  end;
end;

procedure TFEComponentGenerator.GeneratePlan(const APlan: TFELayoutPlan;
  const AArea: TFETargetArea);

  procedure WarnIfTooHigh(AHeight: Integer);
  begin
    if not AArea.Scrolls and (AArea.Overflow or (AHeight > AArea.Height)) then
      FMessages.Add(Format('Os campos não couberam na área livre de "%s". ' +
        'Aumente a altura dele e confira as posições.', [AArea.Path]));
  end;

var
  Parent: TWinControl;
  PageCtrl: TPageControl;
  Sheet: TTabSheet;
  I, W, H: Integer;
begin
  if Length(APlan.Pages) = 0 then Exit;
  Parent := TFETargetFinder.ContainerOf(FRoot, AArea);

  if not APlan.UseTabs then
  begin
    if APlan.Pages[0].UseScrollBox then
      WarnIfTooHigh(0)
    else
      WarnIfTooHigh(APlan.Pages[0].ContentHeight);
    GeneratePage(APlan.Pages[0], Parent, AArea.Left, AArea.Top,
      AArea.Width, AArea.Height);
    Exit;
  end;

  W := AArea.Width;
  H := AArea.Height;
  if AArea.IsPageControl then
  begin
    PageCtrl := TPageControl(Parent);
    for I := 0 to High(APlan.Pages) do
      if not APlan.Pages[I].UseScrollBox then
        WarnIfTooHigh(APlan.Pages[I].ContentHeight + FE_TAB_HEADER_H);
  end
  else
  begin
    Dec(W, 2 * FE_MARGIN);
    Dec(H, 2 * FE_MARGIN);
    for I := 0 to High(APlan.Pages) do
      if not APlan.Pages[I].UseScrollBox then
        H := Max(H, APlan.Pages[I].ContentHeight + FE_TAB_HEADER_H);
    PageCtrl := TPageControl(MakeComponent(Parent, 'TPageControl',
      AArea.Left + FE_MARGIN, AArea.Top + FE_MARGIN, W, H));
    WarnIfTooHigh(H + 2 * FE_MARGIN);
  end;

  for I := 0 to High(APlan.Pages) do
  begin
    { A TPageControl does not accept controls through CreateComponent; add the
      page as the component editor of the IDE does. }
    TCustomTabControl(PageCtrl).Pages.Add(APlan.Pages[I].Caption);
    Sheet := PageCtrl.Pages[PageCtrl.PageCount - 1];
    if FAdded.IndexOf(PageCtrl) < 0 then FTopLevel.Add(Sheet);
    FAdded.Add(Sheet);
    Sheet.Name    := FormEditingHook.CreateUniqueComponentName(Sheet);
    Sheet.Caption := APlan.Pages[I].Caption;
    GeneratePage(APlan.Pages[I], Sheet, 0, 0, W - FE_TAB_FRAME_W,
      H - FE_TAB_HEADER_H);
  end;
  if not AArea.IsPageControl then PageCtrl.PageIndex := 0;
end;

procedure TFEComponentGenerator.GeneratePage(const APage: TFELayoutPage;
  AParent: TWinControl; ALeft, ATop, AWidth, AHeight: Integer);
var
  Box, Parent: TWinControl;
  GI, II: Integer;
begin
  if APage.UseScrollBox then
  begin
    Box := TWinControl(MakeComponent(AParent, 'TScrollBox', ALeft, ATop,
      AWidth, AHeight));
    if (AParent is TTabSheet) and (FAdded.IndexOf(AParent) >= 0) then
      Box.Align := alClient;
    AParent := Box;
    ALeft   := 0;
    ATop    := 0;
  end;

  for GI := 0 to High(APage.Groups) do
    with APage.Groups[GI] do
      if Caption <> '' then
      begin
        Parent := TWinControl(MakeComponent(AParent, 'TGroupBox',
          ALeft + Bounds.Left, ATop + Bounds.Top,
          Bounds.Right - Bounds.Left, Bounds.Bottom - Bounds.Top));
        TGroupBox(Parent).Caption := Caption;
        for II := 0 to High(Items) do
          CreateField(Items[II], Parent, 0, 0);
      end
      else
        for II := 0 to High(Items) do
          CreateField(Items[II], AParent, ALeft + Bounds.Left, ATop + Bounds.Top);
end;

procedure TFEComponentGenerator.CreateField(const AItem: TFELayoutItem;
  AParent: TWinControl; ADX, ADY: Integer);
var
  QConf: TFEQueryConfig;
  FM: TFEFieldMapping;
  Lbl, Ctrl: TComponent;
begin
  QConf := FModel.GetQuery(AItem.QueryIndex);
  FM    := QConf.Fields[AItem.FieldIndex];

  PrepareLookup(FM);
  with AItem.CtrlRect do
    Ctrl := MakeComponent(AParent, FM.ComponentClass, ADX + Left, ADY + Top,
      Right - Left, Bottom - Top);
  Rename(Ctrl, TFEReuseDetector.ControlName(Ctrl.ClassName, FM.FieldName));
  SetupControl(Ctrl, QConf, FM);
  if FModel.Mode = cmDataAware then
  begin
    BindControl(Ctrl, QConf, FM);
    BindLookup(Ctrl, FM);
  end;
  { A check box has one line only. }
  if (Ctrl is TCustomCheckBox) and (TFELayoutEngine.TextWidth(FM.LabelCaption) +
       24 > AItem.CtrlRect.Right - AItem.CtrlRect.Left) then
  begin
    SetOrdProp(Ctrl, 'AutoSize', Ord(False));
    TControl(Ctrl).Width := Scale(AItem.CtrlRect.Right - AItem.CtrlRect.Left);
    FMessages.Add(Format('O texto de %s não cabe na coluna e aparece cortado. ' +
      'Use menos colunas ou um texto menor.', [Ctrl.Name]));
  end;

  if AItem.HasLabel then
  begin
    with AItem.LabelRect do
      Lbl := MakeComponent(AParent, 'TLabel', ADX + Left, ADY + Top,
        Right - Left, Bottom - Top);
    Rename(Lbl, TFEReuseDetector.ControlName('TLabel', FM.FieldName));
    TLabel(Lbl).Caption := FM.LabelCaption;
    with AItem.LabelRect do
      if (Bottom - Top > FE_LABEL_H) or
         (TFELayoutEngine.TextWidth(FM.LabelCaption) > Right - Left) then
      begin
        { It would grow over the next column. }
        TLabel(Lbl).AutoSize := False;
        TLabel(Lbl).WordWrap := True;
        TLabel(Lbl).SetBounds(Scale(ADX + Left), Scale(ADY + Top),
          Scale(Right - Left), Scale(Bottom - Top));
      end;
    if Ctrl is TWinControl then
      TLabel(Lbl).FocusControl := TWinControl(Ctrl);
  end;

  FM.GeneratedName := Ctrl.Name;
  QConf.Fields[AItem.FieldIndex] := FM;
  FModel.SetQuery(AItem.QueryIndex, QConf);
  Inc(FCreated);
end;

procedure TFEComponentGenerator.SetupControl(ACtrl: TComponent;
  const AQConf: TFEQueryConfig; const AMapping: TFEFieldMapping);
var
  R: TFEValidationRule;
  Known: Boolean;
  Checked, Unchecked: string;
begin
  R := AMapping.ValidationRule;

  { Setting Name also changed the text of the control. }
  if TFELayoutEngine.HasOwnCaption(ACtrl.ClassName) then
    SetStrProp(ACtrl, 'Caption', AMapping.LabelCaption)
  else if ACtrl is TCustomMemo then
    TCustomMemo(ACtrl).Lines.Clear
  else if IsPublishedProp(ACtrl, 'Text') then
    SetStrProp(ACtrl, 'Text', '');

  if AMapping.Hint <> '' then
  begin
    TControl(ACtrl).Hint     := AMapping.Hint;
    TControl(ACtrl).ShowHint := True;
  end;

  if AMapping.ReadOnly then
    if IsPublishedProp(ACtrl, 'ReadOnly') then
      SetOrdProp(ACtrl, 'ReadOnly', Ord(True))
    else if ACtrl is TWinControl then
      { e.g. TCheckBox, TComboBox }
      TWinControl(ACtrl).Enabled := False;

  if (AMapping.FieldKind = fkString) and (R.MaxLength > 0) and
     IsPublishedProp(ACtrl, 'MaxLength') then
    SetOrdProp(ACtrl, 'MaxLength', R.MaxLength);

  { TSpinEdit defaults to 0..100, which would silently cut larger values;
    0..0 means unlimited. }
  if ACtrl is TCustomFloatSpinEdit then
  begin
    if not (ACtrl is TCustomSpinEdit) then
    begin
      TCustomFloatSpinEdit(ACtrl).DecimalPlaces :=
        TFEFieldMapper.DecimalsOf(AMapping, Known);
      if not Known then
        FMessages.Add(Format('%s ficou com %d casas decimais, porque o dataset ' +
          'não informa quantas o campo %s tem. Valores com mais casas seriam ' +
          'arredondados.', [ACtrl.Name, TCustomFloatSpinEdit(ACtrl).DecimalPlaces,
          AMapping.FieldName]));
    end;
    TCustomFloatSpinEdit(ACtrl).MinValue := 0;
    TCustomFloatSpinEdit(ACtrl).MaxValue := 0;
    if R.HasMin and R.HasMax and (R.MinValue < R.MaxValue) then
    begin
      TCustomFloatSpinEdit(ACtrl).MinValue := R.MinValue;
      TCustomFloatSpinEdit(ACtrl).MaxValue := R.MaxValue;
    end;
  end;

  if ACtrl is TCustomDateTimePicker then
    case AMapping.FieldKind of
      fkTime:     SetEnumProp(ACtrl, 'Kind', 'dtkTime');
      fkDateTime: SetEnumProp(ACtrl, 'Kind', 'dtkDateTime');
    end;

  if not SplitCheckValues(TFEFieldMapper.CheckValuesOf(AMapping), Checked,
       Unchecked) then Exit;
  if ACtrl is TCustomRadioGroup then
  begin
    TCustomRadioGroup(ACtrl).Items.Text := 'Sim' + LineEnding + 'Não';
    if ACtrl is TDBRadioGroup then
    begin
      TDBRadioGroup(ACtrl).Values.Clear;
      TDBRadioGroup(ACtrl).Values.Add(Checked);
      TDBRadioGroup(ACtrl).Values.Add(Unchecked);
    end;
  end
  else if (ACtrl is TDBCheckBox) and
     ((AMapping.FieldKind <> fkBoolean) or (AMapping.CheckValues <> '')) then
  begin
    TDBCheckBox(ACtrl).ValueChecked   := Checked;
    TDBCheckBox(ACtrl).ValueUnchecked := Unchecked;
  end;
end;

procedure TFEComponentGenerator.BindControl(ACtrl: TComponent;
  const AQConf: TFEQueryConfig; const AMapping: TFEFieldMapping);
var
  DSComp: TComponent;
begin
  if IsPublishedProp(ACtrl, 'DataSource') and (AQConf.DataSourceName <> '') then
  begin
    DSComp := TFEQueryInspector.FindByPath(FRoot, FModel.DataModules,
      AQConf.DataSourceName);
    if (DSComp <> nil) and (GetObjectProp(ACtrl, 'DataSource') <> DSComp) then
      SetObjectProp(ACtrl, 'DataSource', DSComp);
  end;
  if IsPublishedProp(ACtrl, 'DataField') and
     (GetStrProp(ACtrl, 'DataField') <> AMapping.FieldName) then
    SetStrProp(ACtrl, 'DataField', AMapping.FieldName);
end;

procedure TFEComponentGenerator.PrepareLookup(const AMapping: TFEFieldMapping);
begin
  if (FModel.Mode = cmDataAware) and (AMapping.LookupDataset <> '') and
     (AMapping.Source.Origin <> foLookup) and
     SameText(AMapping.ComponentClass, 'TDBLookupComboBox') then
    DataSourceFor(AMapping.LookupDataset, FModel.QueryCount);
end;

{ A lookup field of the dataset needs nothing: the control asks the field. }
procedure TFEComponentGenerator.BindLookup(ACtrl: TComponent;
  const AMapping: TFEFieldMapping);
begin
  if not (ACtrl is TDBLookupComboBox) then Exit;
  { Only values of the list. }
  TDBLookupComboBox(ACtrl).Style := csDropDownList;
  if AMapping.Source.Origin = foLookup then Exit;
  if AMapping.LookupDataset = '' then
  begin
    FMessages.Add(Format('%s ainda não tem lista: preencha ListSource, KeyField ' +
      'e ListField.', [ACtrl.Name]));
    Exit;
  end;
  TDBLookupComboBox(ACtrl).ListSource := TDataSource(TFEQueryInspector.FindByPath(
    FRoot, FModel.DataModules,
    DataSourceFor(AMapping.LookupDataset, FModel.QueryCount)));
  TDBLookupComboBox(ACtrl).KeyField  := AMapping.LookupKey;
  TDBLookupComboBox(ACtrl).ListField := AMapping.LookupDisplay;
end;

{ The code of the form, including unsaved changes in the editor, or nil. }
function TFEComponentGenerator.FormBuffer: TCodeBuffer;
var
  ProjFile: TLazProjectFile;
begin
  Result := nil;
  if not LazarusIDE.BeginCodeTools then Exit;
  ProjFile := LazarusIDE.GetProjectFileWithDesigner(FDesigner);
  if ProjFile <> nil then
    Result := CodeToolBoss.LoadFile(ProjFile.Filename, False, False);
end;

procedure TFEComponentGenerator.AddDataModulesToUses;
var
  Buf: TCodeBuffer;

  procedure AddUnitOf(const ADataset: string);
  var
    DatasetComp: TComponent;
    ProjFile: TLazProjectFile;
  begin
    DatasetComp := TFEQueryInspector.FindByPath(FRoot, FModel.DataModules, ADataset);
    if (DatasetComp = nil) or (DatasetComp.Owner = FRoot) then Exit;
    ProjFile := LazarusIDE.GetProjectFileWithRootComponent(DatasetComp.Owner);
    if Buf = nil then Buf := FormBuffer;
    if (ProjFile = nil) or (Buf = nil) then
      FMessages.Add(Format('Inclua a unit de %s no uses do formulário.',
        [DatasetComp.Owner.Name]))
    else
      TFESourceWriter.EnsureUnitInImplementation(Buf, ProjFile.Unit_Name);
  end;

var
  QI, FI: Integer;
begin
  Buf := nil;
  for QI := 0 to FModel.QueryCount - 1 do
  begin
    if FModel.WantedCount(QI) = 0 then Continue;
    AddUnitOf(FModel.GetQuery(QI).QueryComponentName);
    with FModel.GetQuery(QI) do
      for FI := 0 to High(Fields) do
        if (Fields[FI].LookupDataset <> '') and (Fields[FI].GeneratedName <> '') and
           SameText(Fields[FI].ComponentClass, 'TDBLookupComboBox') then
          AddUnitOf(Fields[FI].LookupDataset);
  end;
end;

{ Only for controls created now; reused ones keep their events. }
procedure TFEComponentGenerator.CreateEventStubs;
var
  QI, FI, EI: Integer;
  FM: TFEFieldMapping;
  Events: TStringArray;
  Ctrl: TComponent;
  Prop: PPropInfo;
  Method: TMethod;
  Name: string;
  Names: TStringList;
  Buf: TCodeBuffer;
begin
  Names := TStringList.Create;
  try
  for QI := 0 to FModel.QueryCount - 1 do
    for FI := 0 to High(FModel.GetQuery(QI).Fields) do
    begin
      FM := FModel.GetQuery(QI).Fields[FI];
      if (FM.GeneratedName = '') or (FM.ExistingComponentName <> '') then Continue;
      Ctrl := FRoot.FindComponent(FM.GeneratedName);
      if Ctrl = nil then Continue;

      Events := FM.EventStubs;
      if Length(Events) = 0 then
      begin
        SetLength(Events, 2);
        Events[0] := 'OnChange';
        Events[1] := 'OnExit';
      end;
      for EI := 0 to High(Events) do
      begin
        Prop := GetPropInfo(Ctrl, Events[EI], [tkMethod]);
        if Prop = nil then Continue;   // e.g. TImage has no OnExit
        Name := Ctrl.Name + Copy(Events[EI], 3, MaxInt);
        Method := GlobalDesignHook.CreateMethod(Name, Prop^.PropType, Ctrl,
          Ctrl.ClassName + '.' + Prop^.Name);
        if Method.Code = nil then
          { JIT methods have only Data; both nil means failure. }
          if Method.Data = nil then
          begin
            FMessages.Add(Format('Não foi possível criar o evento %s de %s.',
              [Events[EI], Ctrl.Name]));
            Continue;
          end;
        SetMethodProp(Ctrl, Prop, Method);
        Names.Add(Name);
      end;
    end;

    if Names.Count > 0 then
    begin
      Buf := FormBuffer;
      if Buf <> nil then
        TFESourceWriter.FillEmptyMethods(Buf, FRoot.ClassName, Names);
    end;
  finally
    Names.Free;
  end;
end;

procedure TFEComponentGenerator.CreateValidation;
var
  QI: Integer;
  QConf: TFEQueryConfig;
  Source, Name, Error, Old: string;
  Buf: TCodeBuffer;
  Written: TStringList;     // method name = fingerprint, kept in the project
  ProjFile: TLazProjectFile;

  { Lets a later generation tell whether the user edited the method. }
  procedure Remember;
  begin
    Written.Values[Name] := TFESourceWriter.Fingerprint(
      TFESourceWriter.MethodText(Buf, FRoot.ClassName, Name));
  end;

begin
  Buf := nil;
  ProjFile := FormProjectFile(FDesigner);
  Written  := TStringList.Create;
  try
  if ProjFile <> nil then
    Written.CommaText := ProjFile.CustomData[METHODS_DATA_KEY];

  for QI := 0 to FModel.QueryCount - 1 do
  begin
    QConf  := FModel.GetQuery(QI);
    if FModel.WantedCount(QI) = 0 then Continue;
    Source := TFEValidationBuilder.BuildMethod(FRoot.ClassName, QConf, FModel.Mode);
    Name   := TFEValidationBuilder.MethodName(QConf);
    if (Source = '') and (Written.IndexOfName(Name) < 0) then Continue;

    if Buf = nil then
    begin
      Buf := FormBuffer;
      if Buf = nil then
      begin
        FMessages.Add('Código de validação não gerado: unit do formulário não encontrada.');
        Exit;
      end;
    end;

    Old := TFESourceWriter.MethodText(Buf, FRoot.ClassName, Name);
    if Source = '' then
    begin
      if Old <> '' then
        FMessages.Add(Format('%s continua na unit, mas os campos não têm mais ' +
          'regras. Apague a função se não precisar dela.', [Name]));
      Continue;
    end;

    if Old <> '' then
    begin
      if TFESourceWriter.Fingerprint(Old) = TFESourceWriter.Fingerprint(Source) then
      begin
        Remember;
        Continue;
      end;
      if Written.Values[Name] <> TFESourceWriter.Fingerprint(Old) then
      begin
        FMessages.Add(Format('%s já existe na unit e não foi alterado, porque ' +
          'foi editado ou criado por uma versão anterior do FormExpert. Confira ' +
          'as regras ou apague a função e gere de novo.', [Name]));
        Continue;
      end;
      if TFESourceWriter.ReplaceMethod(Buf, FRoot.ClassName, Name, Source) then
      begin
        Remember;
        FMessages.Add(Format('%s foi atualizado com as regras atuais.', [Name]));
      end
      else
        FMessages.Add(Format('Não foi possível atualizar %s.', [Name]));
      Continue;
    end;

    case TFESourceWriter.AddMethod(Buf, FRoot.ClassName, Name,
           'function ' + Name + ': Boolean;', Source, Error) of
      amAdded:
        begin
          TFESourceWriter.EnsureUnitInUses(Buf, 'SysUtils');
          TFESourceWriter.EnsureUnitInUses(Buf, 'Dialogs');
          if FModel.Mode = cmDataAware then
            TFESourceWriter.EnsureUnitInUses(Buf, 'DB');
          Remember;
        end;
      amAlreadyExists:
        FMessages.Add(Format('%s já existe na unit e não foi alterado.', [Name]));
      amFailed:
        FMessages.Add(Format('Não foi possível inserir %s: %s',
          [Name, Error]));
    end;
  end;

  if (ProjFile <> nil) and
     (ProjFile.CustomData[METHODS_DATA_KEY] <> Written.CommaText) then
  begin
    ProjFile.CustomData[METHODS_DATA_KEY] := Written.CommaText;
    LazarusIDE.ActiveProject.Modified := True;
  end;
  finally
    Written.Free;
  end;
end;

end.
