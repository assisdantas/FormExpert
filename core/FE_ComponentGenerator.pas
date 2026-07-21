unit FE_ComponentGenerator;

{$mode objfpc}{$H+}

interface

uses
  Classes, FE_Types, FE_WizardModel;

type
  TFEComponentGenerator = class
  public
    procedure Execute(AModel: TFEWizardModel);
  private
    FModel: TFEWizardModel;

    procedure CreateContainers(out APageCtrl: TComponent;
      out AScrollBox: TComponent);
    procedure GenerateForQuery(const AQConf: TFEQueryConfig;
      AParent: TComponent; AOffsetY: Integer);
    procedure CreateFieldPair(const AMapping: TFEFieldMapping;
      const ADataSourceName: string; AParent: TComponent; X, Y: Integer);
    procedure SyncSource;
  end;

implementation

uses
  SysUtils, StrUtils, Math, Controls, Forms, StdCtrls, ExtCtrls, ComCtrls,
  DBCtrls, Spin, DateTimePicker, DBDateTimePicker, DBExtCtrls, DB,
  Dialogs, TypInfo,
  FormEditingIntf, LazIDEIntf,
  FE_FieldMapper, FE_LayoutEngine, FE_SourceWriter, FE_ReuseDetector;

{ ---- helpers ---- }

function ActiveDesigner: TIDesigner;
begin
  if FormEditingHook = nil then Result := nil
  else Result := FormEditingHook.GetCurrentDesigner;
end;

function ActiveLookupRoot: TComponent;
var
  D: TIDesigner;
begin
  D := ActiveDesigner;
  if D = nil then Result := nil
  else Result := D.LookupRoot;
end;

{ CreateUniqueComponentName(TComponent) generates the name from the instance. }
function NameComponent(AComp: TComponent): string;
begin
  if (FormEditingHook <> nil) and (AComp <> nil) then
    Result := FormEditingHook.CreateUniqueComponentName(AComp)
  else if AComp <> nil then
    Result := AComp.ClassName + '1'
  else
    Result := '';
end;

{ Classes.FindClass relies on RegisterClass having already run for
  AClassName — not guaranteed for every LCL control (e.g. TScrollBox is not
  auto-registered on every Lazarus/widgetset combo, unlike TLabel/TEdit).
  Resolve known classes directly from their compiled-in type instead of
  trusting the global class registry, then register them so
  FormEditingHook.CreateComponent's internal streaming can find them too. }
function ResolveComponentClass(const AClassName: string): TComponentClass;
begin
  if AClassName = 'TLabel' then Result := TLabel
  else if AClassName = 'TEdit' then Result := TEdit
  else if AClassName = 'TMemo' then Result := TMemo
  else if AClassName = 'TCheckBox' then Result := TCheckBox
  else if AClassName = 'TComboBox' then Result := TComboBox
  else if AClassName = 'TListBox' then Result := TListBox
  else if AClassName = 'TScrollBox' then Result := TScrollBox
  else if AClassName = 'TPanel' then Result := TPanel
  else if AClassName = 'TImage' then Result := TImage
  else if AClassName = 'TRadioGroup' then Result := TRadioGroup
  else if AClassName = 'TPageControl' then Result := TPageControl
  else if AClassName = 'TTabSheet' then Result := TTabSheet
  else if AClassName = 'TSpinEdit' then Result := TSpinEdit
  else if AClassName = 'TFloatSpinEdit' then Result := TFloatSpinEdit
  else if AClassName = 'TDateTimePicker' then Result := TDateTimePicker
  else if AClassName = 'TDBEdit' then Result := TDBEdit
  else if AClassName = 'TDBMemo' then Result := TDBMemo
  else if AClassName = 'TDBCheckBox' then Result := TDBCheckBox
  else if AClassName = 'TDBComboBox' then Result := TDBComboBox
  else if AClassName = 'TDBText' then Result := TDBText
  else if AClassName = 'TDBImage' then Result := TDBImage
  else if AClassName = 'TDBDateTimePicker' then Result := TDBDateTimePicker
  else if AClassName = 'TDBRadioGroup' then Result := TDBRadioGroup
  else if AClassName = 'TDataSource' then Result := TDataSource
  else
    Result := TComponentClass(GetClass(AClassName));
end;

function MakeComponent(AParent: TComponent; const AClassName,
  ACompUnit: string; X, Y, W, H: Integer): TComponent;
var
  CC: TComponentClass;
begin
  Result := nil;
  CC := ResolveComponentClass(AClassName);
  if CC = nil then Exit;
  if GetClass(CC.ClassName) = nil then
    RegisterClass(CC);
  if FormEditingHook = nil then Exit;
  Result := FormEditingHook.CreateComponent(
    AParent, CC, ACompUnit, X, Y, W, H, False);
end;

{ Ensures AQConf.DataSourceName points to a TDataSource linked to its
  dataset, creating one on the form if none exists yet. }
procedure EnsureDataSource(var AQConf: TFEQueryConfig);
var
  Root, DatasetComp, DSComp: TComponent;
begin
  if AQConf.DataSourceName <> '' then Exit;

  Root := ActiveLookupRoot;
  if Root = nil then Exit;

  DatasetComp := Root.FindComponent(AQConf.QueryComponentName);
  if not (DatasetComp is TDataSet) then Exit;

  DSComp := MakeComponent(Root, 'TDataSource', 'DB', 0, 0, 0, 0);
  if DSComp = nil then Exit;

  DSComp.Name := NameComponent(DSComp);
  TDataSource(DSComp).DataSet := TDataSet(DatasetComp);
  AQConf.DataSourceName := DSComp.Name;
end;

{ ---- TFEComponentGenerator ---- }

procedure TFEComponentGenerator.Execute(AModel: TFEWizardModel);
var
  QI, OffsetY, TabW, TabH: Integer;
  PageCtrl, ScrollBox, Parent: TComponent;
  QConf: TFEQueryConfig;
  TabSheet, TabScrollBox: TComponent;
begin
  FModel := AModel;

  if ActiveLookupRoot = nil then
  begin
    MessageDlg('FormExpert', 'Nenhum formulário ativo no designer.',
      mtError, [mbOK], 0);
    Exit;
  end;

  CreateContainers(PageCtrl, ScrollBox);

  TabW := TControl(ActiveLookupRoot).Width  - FE_MARGIN * 2;
  TabH := TControl(ActiveLookupRoot).Height - FE_MARGIN * 2 - 40;

  OffsetY := 0;
  for QI := 0 to AModel.QueryCount - 1 do
  begin
    QConf := AModel.GetQuery(QI);
    EnsureDataSource(QConf);

    if (AModel.QueryCount > 1) and (PageCtrl <> nil) then
    begin
      if GetClass('TTabSheet') = nil then
        RegisterClass(TTabSheet);
      TabSheet := FormEditingHook.CreateComponent(
        PageCtrl, TTabSheet, 'ComCtrls', 0, 0, 0, 0, False);
      if TabSheet <> nil then
      begin
        TabSheet.Name := NameComponent(TabSheet);
        TTabSheet(TabSheet).Caption :=
          IfThen(QConf.TabCaption <> '', QConf.TabCaption, QConf.QueryComponentName);
      end;
      Parent := TabSheet;

      if FModel.UseScrollBox and (Parent <> nil) then
      begin
        TabScrollBox := MakeComponent(Parent, 'TScrollBox', 'ExtCtrls',
          0, 0, TabW, TabH);
        if TabScrollBox <> nil then
        begin
          TabScrollBox.Name := NameComponent(TabScrollBox);
          Parent := TabScrollBox;
        end;
      end;
    end
    else if ScrollBox <> nil then
      Parent := ScrollBox
    else
      Parent := ActiveLookupRoot;

    GenerateForQuery(QConf, Parent, OffsetY);
    Inc(OffsetY, TFELayoutEngine.TotalHeight(QConf.Fields,
      AModel.ColumnCount, 500) + FE_MARGIN);
  end;

  SyncSource;
end;

procedure TFEComponentGenerator.CreateContainers(out APageCtrl: TComponent;
  out AScrollBox: TComponent);
var
  Root: TComponent;
  W, H: Integer;
begin
  APageCtrl  := nil;
  AScrollBox := nil;
  Root       := ActiveLookupRoot;
  if Root = nil then Exit;

  W := TControl(Root).Width  - FE_MARGIN * 2;
  H := TControl(Root).Height - FE_MARGIN * 2 - 40;

  if FModel.UsePageControl and (FModel.QueryCount > 1) then
  begin
    APageCtrl := MakeComponent(Root, 'TPageControl', 'ComCtrls',
      FE_MARGIN, FE_MARGIN, W, H);
    if APageCtrl <> nil then
      APageCtrl.Name := NameComponent(APageCtrl);
  end;

  { Only pre-created here for the single-parent case (no PageControl, or a
    single query). When PageControl + multiple queries are combined, the
    ScrollBox is instead created per-TabSheet inside Execute. }
  if FModel.UseScrollBox and not (FModel.UsePageControl and (FModel.QueryCount > 1)) then
  begin
    AScrollBox := MakeComponent(Root, 'TScrollBox', 'ExtCtrls',
      FE_MARGIN, FE_MARGIN, W, H);
    if AScrollBox <> nil then
      AScrollBox.Name := NameComponent(AScrollBox);
  end;
end;

procedure TFEComponentGenerator.GenerateForQuery(const AQConf: TFEQueryConfig;
  AParent: TComponent; AOffsetY: Integer);
var
  FI, ColIdx, RowInCol, FormW: Integer;
  X, Y: Integer;
begin
  if AParent is TControl then
    FormW := TControl(AParent).Width
  else
    FormW := 500;

  for FI := 0 to High(AQConf.Fields) do
  begin
    ColIdx   := AQConf.Fields[FI].ColumnIndex;
    RowInCol := FI div Max(FModel.ColumnCount, 1);
    X        := TFELayoutEngine.ColX(ColIdx, FModel.ColumnCount, FormW);
    Y        := AOffsetY + TFELayoutEngine.RowY(RowInCol);
    CreateFieldPair(AQConf.Fields[FI], AQConf.DataSourceName, AParent, X, Y);
  end;
end;

procedure TFEComponentGenerator.CreateFieldPair(const AMapping: TFEFieldMapping;
  const ADataSourceName: string; AParent: TComponent; X, Y: Integer);
var
  Lbl, Ctrl, DSComp: TComponent;
  CompUnit:   string;
  IsReadOnly: Boolean;
begin
  { Reuse existing component if detected }
  if AMapping.ExistingComponentName <> '' then
  begin
    Ctrl := ActiveLookupRoot.FindComponent(AMapping.ExistingComponentName);
    if Ctrl <> nil then
    begin
      if IsPublishedProp(Ctrl, 'DataField') then
        SetStrProp(Ctrl, 'DataField', AMapping.FieldName);
      if (ADataSourceName <> '') and IsPublishedProp(Ctrl, 'DataSource') then
      begin
        DSComp := ActiveLookupRoot.FindComponent(ADataSourceName);
        if DSComp <> nil then
          SetObjectProp(Ctrl, 'DataSource', DSComp);
      end;
      Exit;
    end;
  end;

  CompUnit   := TFEFieldMapper.ComponentUnitName(AMapping.ComponentClass);
  IsReadOnly := AMapping.FieldKind = fkAutoInc;

  { Label }
  Lbl := MakeComponent(AParent, 'TLabel', 'StdCtrls',
    X, Y, AMapping.Width, FE_LABEL_H);
  if Lbl <> nil then
  begin
    Lbl.Name := NameComponent(Lbl);
    SetStrProp(Lbl, 'Caption', AMapping.LabelCaption);
  end;

  { Control }
  Ctrl := MakeComponent(AParent, AMapping.ComponentClass, CompUnit,
    X, Y + FE_LABEL_H + 2, AMapping.Width, AMapping.Height);
  if Ctrl = nil then Exit;

  Ctrl.Name := NameComponent(Ctrl);

  if IsPublishedProp(Ctrl, 'Hint') and (AMapping.Hint <> '') then
    SetStrProp(Ctrl, 'Hint', AMapping.Hint);

  if IsReadOnly and IsPublishedProp(Ctrl, 'ReadOnly') then
    SetOrdProp(Ctrl, 'ReadOnly', Ord(True));

  if FModel.Mode = cmDataAware then
  begin
    if IsPublishedProp(Ctrl, 'DataField') then
      SetStrProp(Ctrl, 'DataField', AMapping.FieldName);

    if (ADataSourceName <> '') and IsPublishedProp(Ctrl, 'DataSource') then
    begin
      DSComp := ActiveLookupRoot.FindComponent(ADataSourceName);
      if DSComp <> nil then
        SetObjectProp(Ctrl, 'DataSource', DSComp);
    end;
  end;
end;

procedure TFEComponentGenerator.SyncSource;
var
  Writer: TFESourceWriter;
  UF: string;
begin
  UF := FModel.TargetUnitFile;
  if UF = '' then Exit;

  Writer := TFESourceWriter.Create;
  try
    Writer.Apply(UF);
  finally
    Writer.Free;
  end;
end;

end.
