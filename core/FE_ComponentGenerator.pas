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
    FTopLevel: TFPList;      // created directly on the root; one undo step each
    FRebound:  array of TFEOldBinding;
    FMessages: TStringList;
    FCreated:  Integer;
    FReused:   Integer;

    function  Scale(AValue: Integer): Integer;
    function  MakeComponent(AParent: TComponent; const AClassName: string;
      X, Y, W, H: Integer): TComponent;
    procedure Rename(AComp: TComponent; const ABaseName: string);
    procedure PrepareDataSources;
    procedure RebindReused;
    procedure Rollback;
    procedure RegisterCreated;
    procedure AddUndoSteps;
    procedure SaveControlOwners;
    { Runs AStep; an error is reported and does not stop the generation. }
    procedure TryStep(AStep: TThreadMethod; const AWhat: string);
    procedure GeneratePlan(const APlan: TFELayoutPlan);
    procedure GeneratePage(const APage: TFELayoutPage; AParent: TWinControl;
      ALeft, ATop, AWidth, AHeight: Integer);
    procedure CreateField(const AItem: TFELayoutItem; AParent: TWinControl;
      ADX, ADY: Integer);
    procedure SetupControl(ACtrl: TComponent; const AQConf: TFEQueryConfig;
      const AMapping: TFEFieldMapping);
    procedure BindControl(ACtrl: TComponent; const AQConf: TFEQueryConfig;
      const AMapping: TFEFieldMapping);
    procedure AddDataModulesToUses;
    function  FormBuffer: TCodeBuffer;
    procedure CreateEventStubs;
    procedure CreateValidation;
  public
    constructor Create(ADesigner: TIDesigner);
    destructor Destroy; override;

    { Stores in AModel the free area of ARoot. }
    class procedure MeasureTarget(ARoot: TComponent; AModel: TFEWizardModel);
    { Fills AModel.ControlOwners from the project. }
    class procedure LoadControlOwners(ADesigner: TIDesigner;
      AModel: TFEWizardModel);
    { Why the fields of AModel cannot be generated on ARoot, or ''. }
    class function FindProblem(ARoot: TComponent; AModel: TFEWizardModel): string;

    { Returns False if nothing was done; see Messages. }
    function Execute(AModel: TFEWizardModel): Boolean;

    property Messages: TStringList read FMessages;   // warnings for the user
    property CreatedCount: Integer read FCreated;    // fields, not components
    property ReusedCount: Integer read FReused;
  end;

implementation

uses
  SysUtils, Types, Math, LCLType, StdCtrls, ExtCtrls, ComCtrls,
  DBCtrls, Spin, DateTimePicker, DBDateTimePicker, DB,
  TypInfo, CodeToolManager,
  FormEditingIntf, LazIDEIntf, PropEdits, ComponentEditors, ComponentReg,
  ProjectIntf,
  FE_FieldMapper, FE_QueryInspector, FE_ReuseDetector, FE_SourceWriter,
  FE_ValidationBuilder;

const
  KnownClasses: array[0..25] of TComponentClass = (
    TLabel, TEdit, TMemo, TCheckBox, TComboBox, TListBox, TGroupBox,
    TScrollBox, TPanel, TImage, TRadioGroup, TPageControl, TSpinEdit,
    TFloatSpinEdit, TDateTimePicker, TDBEdit, TDBMemo, TDBCheckBox,
    TDBComboBox, TDBListBox, TDBText, TDBImage, TDBDateTimePicker,
    TDBRadioGroup, TDBLookupComboBox, TDataSource);

  { An area smaller than this is only used if the whole form is that small. }
  MIN_CONTENT_W = 240;
  MIN_CONTENT_H = 160;

  CUSTOM_DATA_KEY = 'FormExpert';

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

function RootPPI(ARoot: TComponent): Integer;
begin
  Result := 96;
  if (ARoot is TCustomDesignControl) and
     (TCustomDesignControl(ARoot).PixelsPerInch > 0) then
    Result := TCustomDesignControl(ARoot).PixelsPerInch;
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

class procedure TFEComponentGenerator.MeasureTarget(ARoot: TComponent;
  AModel: TFEWizardModel);
var
  I, N, PPI, Below: Integer;
  Win: TWinControl;
  C: TControl;
  Region, Area, R: TRect;
  Obstacles: array of TRect;
  Covered, AtBottom: Boolean;
begin
  if not (ARoot is TWinControl) then Exit;
  Win      := TWinControl(ARoot);
  PPI      := RootPPI(ARoot);
  Region   := Rect(0, 0, MulDiv(Win.ClientWidth, 96, PPI),
    MulDiv(Win.ClientHeight, 96, PPI));
  Covered  := False;
  AtBottom := False;
  Below    := 0;
  N        := 0;
  Obstacles := nil;
  SetLength(Obstacles, Win.ControlCount);
  for I := 0 to Win.ControlCount - 1 do
  begin
    C := Win.Controls[I];
    if C.Owner <> ARoot then Continue;
    R := Rect(MulDiv(C.Left, 96, PPI), MulDiv(C.Top, 96, PPI),
      MulDiv(C.Left + C.Width, 96, PPI), MulDiv(C.Top + C.Height, 96, PPI));
    case C.Align of
      alClient: Covered := True;
      alTop:    Region.Top   := Max(Region.Top, R.Bottom);
      alLeft:   Region.Left  := Max(Region.Left, R.Right);
      alRight:  Region.Right := Min(Region.Right, R.Left);
      alBottom:
        begin
          Region.Bottom := Min(Region.Bottom, R.Top);
          AtBottom := True;
        end;
    else
      { The generated fields bring a margin on the left and at the top. }
      Obstacles[N] := Rect(R.Left - FE_MARGIN, R.Top - FE_MARGIN, R.Right, R.Bottom);
      Inc(N);
      Below := Max(Below, R.Bottom);
    end;
  end;
  SetLength(Obstacles, N);

  AModel.HasRoom := not Covered and TFELayoutEngine.FindFreeRect(Region,
    Obstacles, Max(Min(MIN_CONTENT_W, Region.Right - Region.Left), 1),
    Max(Min(MIN_CONTENT_H, Region.Bottom - Region.Top), 1), Area);
  if not AModel.HasRoom and not Covered and not AtBottom and
     (Region.Right > Region.Left) then
  begin
    { Below everything else: outside the visible part, but on top of nothing. }
    AModel.HasRoom := True;
    Below := Max(Below, Region.Top);
    Area  := Rect(Region.Left, Below, Region.Right, Below + MIN_CONTENT_H);
  end;
  AModel.TargetLeft   := Area.Left;
  AModel.TargetTop    := Area.Top;
  AModel.TargetWidth  := Area.Right - Area.Left;
  AModel.TargetHeight := Area.Bottom - Area.Top;
end;

class function TFEComponentGenerator.FindProblem(ARoot: TComponent;
  AModel: TFEWizardModel): string;
var
  QI, FI: Integer;
  FM: TFEFieldMapping;
  CC: TComponentClass;
  Bad: string;
  AnyNew: Boolean;
begin
  Result := '';
  MeasureTarget(ARoot, AModel);
  TFEReuseDetector.Detect(ARoot, AModel);

  Bad    := '';
  AnyNew := False;
  for QI := 0 to AModel.QueryCount - 1 do
    for FI := 0 to High(AModel.GetQuery(QI).Fields) do
    begin
      FM := AModel.GetQuery(QI).Fields[FI];
      if FM.ExistingComponentName <> '' then Continue;
      AnyNew := True;
      CC := ResolveComponentClass(FM.ComponentClass);
      if (CC = nil) or not CC.InheritsFrom(TControl) then
        Bad := Bad + LineEnding + Format('  %s: %s',
          [FM.FieldName, FM.ComponentClass]);
    end;
  if Bad <> '' then
    Result := 'Estes campos usam um componente que não está instalado na IDE ' +
      'ou não é visual:' + Bad
  else if AnyNew and not AModel.HasRoom then
    Result := 'Não há área livre no formulário para os campos novos. Aumente a ' +
      'altura dele ou mova o que ocupa o espaço, como um painel com Align = alClient.';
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
  Result := MulDiv(AValue, RootPPI(FRoot), 96);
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
  if AParent = FRoot then FTopLevel.Add(Result);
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
begin
  Result   := False;
  FModel   := AModel;
  FCreated := 0;
  FReused  := 0;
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

  Problem := FindProblem(FRoot, FModel);
  if Problem <> '' then
  begin
    FMessages.Add(Problem);
    Exit;
  end;

  try
    if FModel.Mode = cmDataAware then
      PrepareDataSources;
    RebindReused;
    GeneratePlan(TFELayoutEngine.BuildPlan(FModel));
  except
    on E: Exception do
    begin
      Rollback;
      FMessages.Insert(0, 'Nada foi gerado, e o formulário continua como estava.' +
        LineEnding + 'Motivo: ' + E.Message);
      Exit;
    end;
  end;

  { From here on the form is complete. A failure below only costs that step. }
  RegisterCreated;
  if FModel.Mode = cmDataAware then
    TryStep(@AddDataModulesToUses, 'incluir a unit do DataModule no uses')
  else
    TryStep(@SaveControlOwners, 'registrar a origem dos controles no projeto');
  if FModel.GenerateEventStubs then
    TryStep(@CreateEventStubs, 'criar os eventos');
  { The undo steps store a snapshot, so they come after all properties. }
  TryStep(@AddUndoSteps, 'registrar a geração no Desfazer');
  if FModel.GenerateValidation then
    TryStep(@CreateValidation, 'gerar a validação');

  FDesigner.Modified;
  GlobalDesignHook.RefreshPropertyValues;
  Result := (FCreated > 0) or (FReused > 0);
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

{ Points every query to the TDataSource of its dataset, creating it if the form
  has none. }
procedure TFEComponentGenerator.PrepareDataSources;
var
  QI: Integer;
  QConf: TFEQueryConfig;
  DatasetComp, DSComp: TComponent;
begin
  for QI := 0 to FModel.QueryCount - 1 do
  begin
    QConf := FModel.GetQuery(QI);
    if Length(QConf.Fields) = 0 then Continue;
    DatasetComp := TFEQueryInspector.FindByPath(FRoot, FModel.DataModules,
      QConf.QueryComponentName);
    if not (DatasetComp is TDataSet) then
      raise Exception.CreateFmt('Dataset %s não encontrado.',
        [QConf.QueryComponentName]);

    QConf.DataSourceName :=
      TFEQueryInspector.FindDataSourceName(FRoot, TDataSet(DatasetComp));
    if QConf.DataSourceName = '' then
    begin
      DSComp := MakeComponent(FRoot, 'TDataSource', 0, 0, 0, 0);
      if DatasetComp.Owner = FRoot then
        { Next to the dataset. }
        DSComp.DesignInfo := LeftTopToDesignInfo(
          SmallInt(LongRec(DatasetComp.DesignInfo).Lo) + Scale(56),
          SmallInt(LongRec(DatasetComp.DesignInfo).Hi))
      else
        DSComp.DesignInfo := LeftTopToDesignInfo(
          Scale(FModel.TargetLeft + FE_MARGIN + QI * 56),
          Scale(FModel.TargetTop + FE_MARGIN));
      TDataSource(DSComp).DataSet := TDataSet(DatasetComp);
      QConf.DataSourceName := DSComp.Name;
    end;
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
      if QConf.Fields[FI].ExistingComponentName = '' then Continue;
      Ctrl := FRoot.FindComponent(QConf.Fields[FI].ExistingComponentName);
      if Ctrl = nil then Continue;
      QConf.Fields[FI].GeneratedName := Ctrl.Name;
      { The rules must be checked against what is really on the form. }
      QConf.Fields[FI].ComponentClass := Ctrl.ClassName;
      if FModel.Mode = cmDataAware then
      begin
        SetLength(FRebound, Length(FRebound) + 1);
        FRebound[High(FRebound)].Control    := Ctrl;
        FRebound[High(FRebound)].DataSource := GetObjectProp(Ctrl, 'DataSource');
        FRebound[High(FRebound)].DataField  := GetStrProp(Ctrl, 'DataField');
        BindControl(Ctrl, QConf, QConf.Fields[FI]);
      end;
      Inc(FReused);
    end;
    FModel.SetQuery(QI, QConf);
  end;
end;

procedure TFEComponentGenerator.GeneratePlan(const APlan: TFELayoutPlan);

  procedure WarnIfTooHigh(AHeight: Integer; AScrolls: Boolean);
  begin
    if ((AHeight > FModel.TargetHeight) and not AScrolls) or
       (FModel.TargetTop + FModel.TargetHeight >
        MulDiv(FRoot.ClientHeight, 96, RootPPI(FRoot))) then
      FMessages.Add('Os campos não couberam na área livre do formulário. ' +
        'Aumente o formulário e confira as posições.');
  end;

var
  PageCtrl: TPageControl;
  Sheet: TTabSheet;
  I, W, H: Integer;
begin
  if Length(APlan.Pages) = 0 then Exit;   // everything already on the form

  if not APlan.UseTabs then
  begin
    WarnIfTooHigh(APlan.Pages[0].ContentHeight, APlan.Pages[0].UseScrollBox);
    GeneratePage(APlan.Pages[0], FRoot, FModel.TargetLeft, FModel.TargetTop,
      FModel.TargetWidth, FModel.TargetHeight);
    Exit;
  end;

  W := FModel.TargetWidth  - 2 * FE_MARGIN;
  H := FModel.TargetHeight - 2 * FE_MARGIN;
  for I := 0 to High(APlan.Pages) do
    if not APlan.Pages[I].UseScrollBox then
      H := Max(H, APlan.Pages[I].ContentHeight + FE_TAB_HEADER_H);

  PageCtrl := TPageControl(MakeComponent(FRoot, 'TPageControl',
    FModel.TargetLeft + FE_MARGIN, FModel.TargetTop + FE_MARGIN, W, H));
  WarnIfTooHigh(H + 2 * FE_MARGIN, False);

  for I := 0 to High(APlan.Pages) do
  begin
    { A TPageControl does not accept controls through CreateComponent; add the
      page as the component editor of the IDE does. }
    TCustomTabControl(PageCtrl).Pages.Add(APlan.Pages[I].Caption);
    Sheet := PageCtrl.Pages[PageCtrl.PageCount - 1];
    FAdded.Add(Sheet);
    Sheet.Name    := FormEditingHook.CreateUniqueComponentName(Sheet);
    Sheet.Caption := APlan.Pages[I].Caption;
    GeneratePage(APlan.Pages[I], Sheet, 0, 0, W - FE_TAB_FRAME_W,
      H - FE_TAB_HEADER_H);
  end;
  PageCtrl.PageIndex := 0;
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
    if AParent <> FRoot then Box.Align := alClient;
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

  with AItem.CtrlRect do
    Ctrl := MakeComponent(AParent, FM.ComponentClass, ADX + Left, ADY + Top,
      Right - Left, Bottom - Top);
  Rename(Ctrl, TFEReuseDetector.ControlName(Ctrl.ClassName, FM.FieldName));
  SetupControl(Ctrl, QConf, FM);
  if FModel.Mode = cmDataAware then
    BindControl(Ctrl, QConf, FM);

  if AItem.HasLabel then
  begin
    with AItem.LabelRect do
      Lbl := MakeComponent(AParent, 'TLabel', ADX + Left, ADY + Top,
        Right - Left, Bottom - Top);
    Rename(Lbl, TFEReuseDetector.ControlName('TLabel', FM.FieldName));
    TLabel(Lbl).Caption := FM.LabelCaption;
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

  if (AMapping.FieldKind = fkAutoInc) and IsPublishedProp(ACtrl, 'ReadOnly') then
    SetOrdProp(ACtrl, 'ReadOnly', Ord(True));

  if (AMapping.FieldKind = fkString) and (R.MaxLength > 0) and
     IsPublishedProp(ACtrl, 'MaxLength') then
    SetOrdProp(ACtrl, 'MaxLength', R.MaxLength);

  { TSpinEdit defaults to 0..100, which would silently cut larger values;
    0..0 means unlimited. }
  if ACtrl is TCustomFloatSpinEdit then
  begin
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

  if (ACtrl is TCustomRadioGroup) and (AMapping.FieldKind = fkBoolean) then
  begin
    TCustomRadioGroup(ACtrl).Items.Text := 'Sim' + LineEnding + 'Não';
    if ACtrl is TDBRadioGroup then
      TDBRadioGroup(ACtrl).Values.Text := 'True' + LineEnding + 'False';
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
  QI: Integer;
  DatasetComp: TComponent;
  ProjFile: TLazProjectFile;
  Buf: TCodeBuffer;
begin
  Buf := nil;
  for QI := 0 to FModel.QueryCount - 1 do
  begin
    DatasetComp := TFEQueryInspector.FindByPath(FRoot, FModel.DataModules,
      FModel.GetQuery(QI).QueryComponentName);
    if (DatasetComp = nil) or (DatasetComp.Owner = FRoot) then Continue;
    ProjFile := LazarusIDE.GetProjectFileWithRootComponent(DatasetComp.Owner);
    if Buf = nil then Buf := FormBuffer;
    if (ProjFile = nil) or (Buf = nil) then
      FMessages.Add(Format('Inclua a unit de %s no uses do formulário.',
        [DatasetComp.Owner.Name]))
    else
      TFESourceWriter.EnsureUnitInImplementation(Buf, ProjFile.Unit_Name);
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
  Source, Name, Error: string;
  Buf: TCodeBuffer;
begin
  Buf := nil;
  for QI := 0 to FModel.QueryCount - 1 do
  begin
    QConf  := FModel.GetQuery(QI);
    Source := TFEValidationBuilder.BuildMethod(FRoot.ClassName, QConf, FModel.Mode);
    if Source = '' then Continue;
    Name := TFEValidationBuilder.MethodName(QConf);

    if Buf = nil then
    begin
      Buf := FormBuffer;
      if Buf = nil then
      begin
        FMessages.Add('Código de validação não gerado: unit do formulário não encontrada.');
        Exit;
      end;
    end;

    case TFESourceWriter.AddMethod(Buf, FRoot.ClassName, Name,
           'function ' + Name + ': Boolean;', Source, Error) of
      amAdded:
        begin
          TFESourceWriter.EnsureUnitInUses(Buf, 'SysUtils');
          TFESourceWriter.EnsureUnitInUses(Buf, 'Dialogs');
          if FModel.Mode = cmDataAware then
            TFESourceWriter.EnsureUnitInUses(Buf, 'DB');
        end;
      amAlreadyExists:
        FMessages.Add(Format('%s já existe na unit e não foi alterado.', [Name]));
      amFailed:
        FMessages.Add(Format('Não foi possível inserir %s: %s',
          [Name, Error]));
    end;
  end;
end;

end.
