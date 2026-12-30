unit FE_FieldOptions;

{$mode objfpc}{$H+}

{ Settings that only some components have: decimal places, the values of a check
  box and the list of a lookup combo box. Built in code, like the wizard form. }

interface

uses
  Classes, Forms, Controls, StdCtrls, Spin, DB, FE_Types, FE_WizardModel;

type
  TFEFieldOptions = class(TForm)
  private
    FModel:     TFEWizardModel;
    FRoot:      TComponent;
    FDatasets:  TStringList;
    FTop:       Integer;
    { Only those the component needs exist. }
    FSpinDecimals:  TSpinEdit;
    FEdtChecked:    TEdit;
    FEdtUnchecked:  TEdit;
    FCmbDataset:    TComboBox;
    FCmbKey:        TComboBox;
    FCmbDisplay:    TComboBox;

    function  AddRow(AClass: TWinControlClass; const ACaption: string): TWinControl;
    procedure AddNote(const AText: string);
    procedure Build(const AMapping: TFEFieldMapping);
    procedure DatasetChange(Sender: TObject);
    { Returns what is missing, or ''. }
    function  Store(var AMapping: TFEFieldMapping): string;
  public
    constructor CreateNew(AOwner: TComponent; Num: Integer = 0); override;
    destructor Destroy; override;

    class function HasOptions(const AMapping: TFEFieldMapping): Boolean;
    { True if the user confirmed; AMapping then has the new settings. }
    class function Edit(AModel: TFEWizardModel; ARoot: TComponent;
      var AMapping: TFEFieldMapping): Boolean;
  end;

implementation

uses
  SysUtils, StrUtils, Dialogs, FE_FieldMapper, FE_QueryInspector,
  FE_SuggestionRules;

function IsCheck(const AClass: string): Boolean;
begin
  { The plain controls have no values: the code of the user reads Checked. }
  Result := AnsiMatchText(AClass, ['TDBCheckBox', 'TDBRadioGroup']);
end;

function IsLookup(const AMapping: TFEFieldMapping): Boolean;
begin
  Result := SameText(AMapping.ComponentClass, 'TDBLookupComboBox') and
    (AMapping.Source.Origin <> foLookup);
end;

class function TFEFieldOptions.HasOptions(const AMapping: TFEFieldMapping): Boolean;
begin
  Result := SameText(AMapping.ComponentClass, 'TFloatSpinEdit') or
    IsCheck(AMapping.ComponentClass) or IsLookup(AMapping);
end;

constructor TFEFieldOptions.CreateNew(AOwner: TComponent; Num: Integer);
begin
  inherited CreateNew(AOwner, Num);
  BorderStyle := bsDialog;
  Position    := poOwnerFormCenter;
  ClientWidth := 420;
  FTop        := 16;
end;

destructor TFEFieldOptions.Destroy;
begin
  FDatasets.Free;
  inherited Destroy;
end;

function TFEFieldOptions.AddRow(AClass: TWinControlClass;
  const ACaption: string): TWinControl;
var
  L: TLabel;
begin
  L := TLabel.Create(Self);
  L.Parent  := Self;
  L.Caption := ACaption;
  L.SetBounds(16, FTop + 4, 150, 18);
  Result := AClass.Create(Self);
  Result.Parent := Self;
  Result.SetBounds(176, FTop, 228, 24);
  L.FocusControl := Result;
  Inc(FTop, 34);
end;

procedure TFEFieldOptions.AddNote(const AText: string);
var
  L: TLabel;
begin
  L := TLabel.Create(Self);
  L.Parent   := Self;
  L.AutoSize := False;
  L.WordWrap := True;
  L.Caption  := AText;
  L.SetBounds(16, FTop, 388, 36);
  Inc(FTop, 44);
end;

procedure TFEFieldOptions.Build(const AMapping: TFEFieldMapping);
var
  Known: Boolean;
  A, B: string;
  Btn: TButton;
begin
  Caption := 'Opções de ' + AMapping.FieldName + ' (' + AMapping.ComponentClass + ')';

  if SameText(AMapping.ComponentClass, 'TFloatSpinEdit') then
  begin
    FSpinDecimals := TSpinEdit(AddRow(TSpinEdit, 'Casas decimais:'));
    FSpinDecimals.MinValue := 0;
    FSpinDecimals.MaxValue := FE_MAX_DECIMALS;
    FSpinDecimals.Value    := TFEFieldMapper.DecimalsOf(AMapping, Known);
    if not Known then
      AddNote('O dataset não informa quantas casas o campo tem. Valores com ' +
        'mais casas do que estas seriam arredondados.');
  end;

  if IsCheck(AMapping.ComponentClass) then
  begin
    SplitCheckValues(TFEFieldMapper.CheckValuesOf(AMapping), A, B);
    FEdtChecked := TEdit(AddRow(TEdit, 'Valor de "Sim":'));
    FEdtChecked.Text := A;
    FEdtUnchecked := TEdit(AddRow(TEdit, 'Valor de "Não":'));
    FEdtUnchecked.Text := B;
    AddNote('São os valores gravados no campo, por exemplo S e N ou 1 e 0.');
  end;

  if IsLookup(AMapping) then
  begin
    FCmbDataset := TComboBox(AddRow(TComboBox, 'Dataset da lista:'));
    FCmbDataset.Style := csDropDownList;
    FDatasets := TFEQueryInspector.FindDatasets(FRoot, FModel.DataModules);
    FCmbDataset.Items.Assign(FDatasets);
    FCmbDataset.ItemIndex := FDatasets.IndexOf(AMapping.LookupDataset);
    FCmbDataset.OnChange := @DatasetChange;
    FCmbKey := TComboBox(AddRow(TComboBox, 'Campo gravado (chave):'));
    FCmbDisplay := TComboBox(AddRow(TComboBox, 'Campo exibido:'));
    DatasetChange(nil);
    FCmbKey.Text     := AMapping.LookupKey;
    FCmbDisplay.Text := AMapping.LookupDisplay;
    AddNote('A chave é o campo da lista com o mesmo valor de ' +
      AMapping.FieldName + '.');
  end;

  Btn := TButton.Create(Self);
  Btn.Parent := Self;
  Btn.Caption := 'OK';
  Btn.Default := True;
  Btn.ModalResult := mrOK;
  Btn.SetBounds(212, FTop + 4, 92, 28);
  Btn := TButton.Create(Self);
  Btn.Parent := Self;
  Btn.Caption := 'Cancelar';
  Btn.Cancel := True;
  Btn.ModalResult := mrCancel;
  Btn.SetBounds(312, FTop + 4, 92, 28);
  ClientHeight := FTop + 48;
end;

procedure TFEFieldOptions.DatasetChange(Sender: TObject);
var
  I: Integer;
  List: TFEFieldMappings;
begin
  FCmbKey.Clear;
  FCmbDisplay.Clear;
  I := FCmbDataset.ItemIndex;
  if I < 0 then Exit;
  { Without fields the names can still be typed. }
  List := TFEQueryInspector.ReadFieldMappings(TDataSet(FDatasets.Objects[I]),
    cmDataAware);
  for I := 0 to High(List) do
  begin
    FCmbKey.Items.Add(List[I].FieldName);
    FCmbDisplay.Items.Add(List[I].FieldName);
  end;
end;

function TFEFieldOptions.Store(var AMapping: TFEFieldMapping): string;
var
  Known: Boolean;
  A, B, Values: string;
begin
  Result := '';
  if FEdtChecked <> nil then
  begin
    Values := Trim(FEdtChecked.Text) + ';' + Trim(FEdtUnchecked.Text);
    if not SplitCheckValues(Values, A, B) then
      Exit('Informe dois valores diferentes, sem ponto e vírgula.');
    if Values <> TFEFieldMapper.CheckValuesOf(AMapping) then
      AMapping.CheckValues := Values;
  end;
  if FCmbDataset <> nil then
  begin
    if (FCmbDataset.ItemIndex < 0) or (Trim(FCmbKey.Text) = '') or
       (Trim(FCmbDisplay.Text) = '') then
      Exit('Escolha o dataset da lista, o campo gravado e o campo exibido.');
    AMapping.LookupDataset := FCmbDataset.Text;
    AMapping.LookupKey     := Trim(FCmbKey.Text);
    AMapping.LookupDisplay := Trim(FCmbDisplay.Text);
  end;
  if FSpinDecimals <> nil then
    { Confirming a guess makes it a decision. }
    if (FSpinDecimals.Value <> TFEFieldMapper.DecimalsOf(AMapping, Known)) or
       not Known then
    begin
      AMapping.HasDecimals := True;
      AMapping.Decimals    := FSpinDecimals.Value;
    end;
end;

class function TFEFieldOptions.Edit(AModel: TFEWizardModel; ARoot: TComponent;
  var AMapping: TFEFieldMapping): Boolean;
var
  F: TFEFieldOptions;
  Error: string;
begin
  F := TFEFieldOptions.CreateNew(Screen.ActiveCustomForm);
  try
    F.FModel := AModel;
    F.FRoot  := ARoot;
    F.Build(AMapping);
    repeat
      Result := F.ShowModal = mrOK;
      if not Result then Exit;
      Error := F.Store(AMapping);
      if Error <> '' then
        MessageDlg('FormExpert', Error, mtWarning, [mbOK], 0);
    until Error = '';
  finally
    F.Free;
  end;
end;

end.
