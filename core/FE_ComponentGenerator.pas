unit FE_ComponentGenerator;

{$mode objfpc}{$H+}

{ Creates the components of a TFEWizardModel on the form being designed.

  FormEditingHook.CreateComponent only creates the instance. To make it part of
  the project the generator also has to
    - call GlobalDesignHook.PersistentAdded, which makes the IDE declare the
      variable in the form class and complete the uses clause;
    - call AddUndoAction for every top-level component;
    - call Designer.Modified, or the form is not saved. }

interface

uses
  Classes, Controls, Forms, CodeCache, FE_Types, FE_WizardModel, FE_LayoutEngine;

type
  TFEComponentGenerator = class
  private
    FModel:    TFEWizardModel;
    FDesigner: TIDesigner;
    FRoot:     TWinControl;
    FAdded:    TFPList;      // every created component, in creation order
    FTopLevel: TFPList;      // created directly on the root; one undo step each
    FMessages: TStringList;
    FCreated:  Integer;
    FReused:   Integer;

    function  Scale(AValue: Integer): Integer;
    function  MakeComponent(AParent: TComponent; const AClassName: string;
      X, Y, W, H: Integer): TComponent;
    procedure Rename(AComp: TComponent; const ABaseName: string);
    procedure PrepareDataSources;
    procedure RebindReused;
    procedure GeneratePlan(const APlan: TFELayoutPlan);
    procedure GeneratePage(const APage: TFELayoutPage; AParent: TWinControl;
      ATop, AWidth, AHeight: Integer);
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

    { Returns False if nothing could be done; see Messages. }
    function Execute(AModel: TFEWizardModel): Boolean;

    property Messages: TStringList read FMessages;   // warnings for the user
    property CreatedCount: Integer read FCreated;    // fields, not components
    property ReusedCount: Integer read FReused;
  end;

implementation

uses
  SysUtils, Math, LCLType, StdCtrls, ExtCtrls, ComCtrls,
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

  MIN_CONTENT_H = 160;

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
  I, PPI, Bottom: Integer;
  Win: TWinControl;
begin
  if not (ARoot is TWinControl) then Exit;
  Win    := TWinControl(ARoot);
  PPI    := RootPPI(ARoot);
  Bottom := 0;
  for I := 0 to Win.ControlCount - 1 do
    if (Win.Controls[I].Owner = ARoot) and
       (Win.Controls[I].Align in [alNone, alTop]) then
      Bottom := Max(Bottom, Win.Controls[I].Top + Win.Controls[I].Height);
  AModel.TargetTop    := MulDiv(Bottom, 96, PPI);
  AModel.TargetWidth  := Max(MulDiv(Win.ClientWidth, 96, PPI), 120);
  AModel.TargetHeight := Max(MulDiv(Win.ClientHeight, 96, PPI) - AModel.TargetTop,
    MIN_CONTENT_H);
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
  Result := nil;
  CC := ResolveComponentClass(AClassName);
  if CC = nil then
  begin
    FMessages.Add(Format('A classe %s não está instalada na IDE.', [AClassName]));
    Exit;
  end;
  Result := FormEditingHook.CreateComponent(AParent, CC,
    TFEFieldMapper.ComponentUnitName(CC.ClassName),
    Scale(X), Scale(Y), Scale(W), Scale(H), False);
  if Result = nil then
  begin
    FMessages.Add(Format('A IDE não conseguiu criar um %s.', [AClassName]));
    Exit;
  end;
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
  I: Integer;
  CompDesigner: TComponentEditorDesigner;
begin
  Result   := False;
  FModel   := AModel;
  FCreated := 0;
  FReused  := 0;
  FAdded.Clear;
  FTopLevel.Clear;
  FMessages.Clear;

  if (FDesigner = nil) or not (FDesigner.LookupRoot is TWinControl) then
  begin
    FMessages.Add('Nenhum formulário ou frame ativo no designer.');
    Exit;
  end;
  FRoot := TWinControl(FDesigner.LookupRoot);

  MeasureTarget(FRoot, FModel);
  TFEReuseDetector.Detect(FRoot, FModel);

  try
    if FModel.Mode = cmDataAware then
      PrepareDataSources;
    RebindReused;
    GeneratePlan(TFELayoutEngine.BuildPlan(FModel));
  finally
    { Even after an exception: what already is on the form must be known to the
      IDE. }
    for I := 0 to FAdded.Count - 1 do
      GlobalDesignHook.PersistentAdded(TComponent(FAdded[I]), False);
    FDesigner.Modified;
  end;

  if FModel.Mode = cmDataAware then AddDataModulesToUses;
  if FModel.GenerateEventStubs then CreateEventStubs;

  { The undo steps store a snapshot, so they come after all properties. }
  if FDesigner is TComponentEditorDesigner then
  begin
    CompDesigner := TComponentEditorDesigner(FDesigner);
    for I := 0 to FTopLevel.Count - 1 do
      CompDesigner.AddUndoAction(TComponent(FTopLevel[I]), uopAdd, I = 0,
        'Name', '', TComponent(FTopLevel[I]).Name);
  end;

  if FModel.GenerateValidation then CreateValidation;

  FDesigner.Modified;
  GlobalDesignHook.RefreshPropertyValues;
  Result := (FCreated > 0) or (FReused > 0);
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
    begin
      FMessages.Add(Format('Dataset %s não encontrado.',
        [QConf.QueryComponentName]));
      Continue;
    end;

    QConf.DataSourceName :=
      TFEQueryInspector.FindDataSourceName(FRoot, TDataSet(DatasetComp));
    if QConf.DataSourceName = '' then
    begin
      DSComp := MakeComponent(FRoot, 'TDataSource', 0, 0, 0, 0);
      if DSComp = nil then Continue;
      if DatasetComp.Owner = FRoot then
        { Next to the dataset. }
        DSComp.DesignInfo := LeftTopToDesignInfo(
          SmallInt(LongRec(DatasetComp.DesignInfo).Lo) + Scale(56),
          SmallInt(LongRec(DatasetComp.DesignInfo).Hi))
      else
        DSComp.DesignInfo := LeftTopToDesignInfo(
          Scale(FE_MARGIN + QI * 56), Scale(FE_MARGIN));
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
        BindControl(Ctrl, QConf, QConf.Fields[FI]);
      Inc(FReused);
    end;
    FModel.SetQuery(QI, QConf);
  end;
end;

procedure TFEComponentGenerator.GeneratePlan(const APlan: TFELayoutPlan);
var
  PageCtrl: TPageControl;
  Sheet: TTabSheet;
  I, W, H: Integer;
begin
  if Length(APlan.Pages) = 0 then Exit;   // everything already on the form

  if not APlan.UseTabs then
  begin
    GeneratePage(APlan.Pages[0], FRoot, FModel.TargetTop,
      FModel.TargetWidth, FModel.TargetHeight);
    Exit;
  end;

  W := FModel.TargetWidth  - 2 * FE_MARGIN;
  H := FModel.TargetHeight - 2 * FE_MARGIN;
  for I := 0 to High(APlan.Pages) do
    if not APlan.Pages[I].UseScrollBox then
      H := Max(H, APlan.Pages[I].ContentHeight + FE_TAB_HEADER_H);

  PageCtrl := TPageControl(MakeComponent(FRoot, 'TPageControl',
    FE_MARGIN, FModel.TargetTop + FE_MARGIN, W, H));
  if PageCtrl = nil then Exit;

  for I := 0 to High(APlan.Pages) do
  begin
    { A TPageControl does not accept controls through CreateComponent; add the
      page as the component editor of the IDE does. }
    TCustomTabControl(PageCtrl).Pages.Add(APlan.Pages[I].Caption);
    Sheet := PageCtrl.Pages[PageCtrl.PageCount - 1];
    Sheet.Name    := FormEditingHook.CreateUniqueComponentName(Sheet);
    Sheet.Caption := APlan.Pages[I].Caption;
    FAdded.Add(Sheet);
    GeneratePage(APlan.Pages[I], Sheet, 0, W - FE_TAB_FRAME_W,
      H - FE_TAB_HEADER_H);
  end;
  PageCtrl.PageIndex := 0;
end;

procedure TFEComponentGenerator.GeneratePage(const APage: TFELayoutPage;
  AParent: TWinControl; ATop, AWidth, AHeight: Integer);
var
  Box, Parent: TWinControl;
  GI, II: Integer;
begin
  if APage.UseScrollBox then
  begin
    Box := TWinControl(MakeComponent(AParent, 'TScrollBox', 0, ATop,
      AWidth, AHeight));
    if Box <> nil then
    begin
      if AParent <> FRoot then Box.Align := alClient;
      AParent := Box;
      ATop    := 0;
    end;
  end;

  for GI := 0 to High(APage.Groups) do
    with APage.Groups[GI] do
      if Caption <> '' then
      begin
        Parent := TWinControl(MakeComponent(AParent, 'TGroupBox',
          Bounds.Left, ATop + Bounds.Top,
          Bounds.Right - Bounds.Left, Bounds.Bottom - Bounds.Top));
        if Parent = nil then Continue;
        TGroupBox(Parent).Caption := Caption;
        for II := 0 to High(Items) do
          CreateField(Items[II], Parent, 0, 0);
      end
      else
        for II := 0 to High(Items) do
          CreateField(Items[II], AParent, Bounds.Left, ATop + Bounds.Top);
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

  { Control first: without it there is no point in having the label. }
  with AItem.CtrlRect do
    Ctrl := MakeComponent(AParent, FM.ComponentClass, ADX + Left, ADY + Top,
      Right - Left, Bottom - Top);
  if Ctrl = nil then
  begin
    FMessages.Add(Format('Campo %s não foi gerado.', [FM.FieldName]));
    Exit;
  end;
  Rename(Ctrl, TFEReuseDetector.ControlName(Ctrl.ClassName, FM.FieldName));
  SetupControl(Ctrl, QConf, FM);
  if FModel.Mode = cmDataAware then
    BindControl(Ctrl, QConf, FM);

  if AItem.HasLabel then
  begin
    with AItem.LabelRect do
      Lbl := MakeComponent(AParent, 'TLabel', ADX + Left, ADY + Top,
        Right - Left, Bottom - Top);
    if Lbl <> nil then
    begin
      Rename(Lbl, TFEReuseDetector.ControlName('TLabel', FM.FieldName));
      TLabel(Lbl).Caption := FM.LabelCaption;
      if Ctrl is TWinControl then
        TLabel(Lbl).FocusControl := TWinControl(Ctrl);
    end;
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
