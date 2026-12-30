unit FE_StepValidation;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Grids, Spin,
  FE_Types, FE_WizardModel, Math;

type
  { Step 5 — per-field validation rules. }
  TFEStepValidation = class(TFrame)
    GridValid:  TStringGrid;
    PanDetail:  TPanel;
    LblDetail:  TLabel;
    ChkRequired: TCheckBox;
    LblNote:    TLabel;
    LblMinLen:  TLabel;
    SpinMinLen: TSpinEdit;
    LblMaxLen:  TLabel;
    SpinMaxLen: TSpinEdit;
    LblMinVal:  TLabel;
    EdtMinVal:  TEdit;
    LblMaxVal:  TLabel;
    EdtMaxVal:  TEdit;
  private
    FModel:      TFEWizardModel;
    FCurrentRow: Integer;

    procedure InitGrid;
    procedure FillGrid;
    procedure ShowRule(ARow: Integer; const ARule: TFEValidationRule);
    function  ReadRule(out ARule: TFEValidationRule; out AError: string): Boolean;
    procedure GridSelectCell(Sender: TObject; ACol, ARow: Integer;
      var CanSelect: Boolean);
    procedure DetailChanged(Sender: TObject);
    procedure LoadRowDetails(ARow: Integer);
    procedure SaveRowDetails(ARow: Integer);
    procedure ShowNote;
    function  RowToQueryField(ARow: Integer; out QIdx, FIdx: Integer): Boolean;
  public
    constructor Create(AOwner: TComponent); override;

    { Call once after Create to bind the model. }
    procedure Init(AModel: TFEWizardModel);
    { Re-populate the grid (call when entering step 5). }
    procedure LoadFromModel;
    procedure SaveToModel;
    function  Validate: Boolean;
    { What is wrong with the values being edited, or ''. }
    function  Problem: string;
  end;

const
  VC_FIELD    = 0;
  VC_REQUIRED = 1;
  VC_MINLEN   = 2;
  VC_MAXLEN   = 3;
  VC_MINVAL   = 4;
  VC_MAXVAL   = 5;

implementation

{$R *.lfm}

uses
  Dialogs, StrUtils, FE_ValidationBuilder;

constructor TFEStepValidation.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCurrentRow := -1;
  InitGrid;
  GridValid.OnSelectCell := @GridSelectCell;
  ChkRequired.OnChange   := @DetailChanged;
  SpinMinLen.OnChange    := @DetailChanged;
  SpinMaxLen.OnChange    := @DetailChanged;
  EdtMinVal.OnChange     := @DetailChanged;
  EdtMaxVal.OnChange     := @DetailChanged;
end;

procedure TFEStepValidation.InitGrid;
begin
  GridValid.ColWidths[VC_FIELD]    := 200;
  GridValid.ColWidths[VC_MINVAL]   := 80;
  GridValid.ColWidths[VC_MAXVAL]   := 80;
  GridValid.Cells[VC_MINVAL,   0] := 'Mín. valor';
  GridValid.Cells[VC_MAXVAL,   0] := 'Máx. valor';
  GridValid.ColWidths[VC_REQUIRED] := 80;
  GridValid.ColWidths[VC_MINLEN]   := 80;
  GridValid.ColWidths[VC_MAXLEN]   := 80;
  GridValid.Cells[VC_FIELD,    0] := 'Campo';
  GridValid.Cells[VC_REQUIRED, 0] := 'Obrigatório';
  GridValid.Cells[VC_MINLEN,   0] := 'Mín. tam.';
  GridValid.Cells[VC_MAXLEN,   0] := 'Máx. tam.';
end;

procedure TFEStepValidation.Init(AModel: TFEWizardModel);
begin
  FModel := AModel;
end;

procedure TFEStepValidation.FillGrid;
var
  QI, FI, Row: Integer;
  FM: TFEFieldMapping;
begin
  GridValid.RowCount := Max(FModel.TotalWantedCount + 1, 2);
  Row := 1;
  for QI := 0 to FModel.QueryCount - 1 do
    for FI := 0 to High(FModel.GetQuery(QI).Fields) do
    begin
      FM := FModel.GetQuery(QI).Fields[FI];
      if not TFEValidationBuilder.CanValidate(FM) then Continue;
      GridValid.Cells[VC_FIELD, Row] := IfThen(FModel.QueryCount > 1,
        FModel.GetQuery(QI).QueryComponentName + '.', '') + FM.FieldName;
      ShowRule(Row, FM.ValidationRule);
      Inc(Row);
    end;
  if Row = 1 then
  begin
    GridValid.Rows[1].Clear;
    GridValid.Cells[VC_FIELD, 1] := '(nenhum campo editável)';
  end;
  GridValid.RowCount := Max(Row, 2);
  PanDetail.Enabled  := Row > 1;
  LblNote.Caption    := '';
end;

procedure TFEStepValidation.LoadFromModel;
begin
  FCurrentRow := -1;
  FillGrid;
  GridValid.Row := 1;
  FCurrentRow := 1;
  LoadRowDetails(1);
end;

function TFEStepValidation.RowToQueryField(ARow: Integer;
  out QIdx, FIdx: Integer): Boolean;
var
  QI, FI, R: Integer;
begin
  Result := False;
  R := 1;
  for QI := 0 to FModel.QueryCount - 1 do
    for FI := 0 to High(FModel.GetQuery(QI).Fields) do
    begin
      if not TFEValidationBuilder.CanValidate(FModel.GetQuery(QI).Fields[FI]) then
        Continue;
      if R = ARow then
      begin
        QIdx := QI; FIdx := FI; Result := True; Exit;
      end;
      Inc(R);
    end;
end;

procedure TFEStepValidation.GridSelectCell(Sender: TObject; ACol, ARow: Integer;
  var CanSelect: Boolean);
begin
  CanSelect := True;
  if ARow < 1 then Exit;
  if FCurrentRow <> ARow then
  begin
    { Stay on the row while its values are invalid. }
    if not Validate then
    begin
      CanSelect := False;
      Exit;
    end;
    FCurrentRow := ARow;
    LoadRowDetails(ARow);
  end;
end;

procedure TFEStepValidation.ShowRule(ARow: Integer; const ARule: TFEValidationRule);
begin
  GridValid.Cells[VC_REQUIRED, ARow] := IfThen(ARule.Required, 'Sim', 'Não');
  GridValid.Cells[VC_MINLEN, ARow] :=
    IfThen(ARule.MinLength > 0, IntToStr(ARule.MinLength), '');
  GridValid.Cells[VC_MAXLEN, ARow] :=
    IfThen(ARule.MaxLength > 0, IntToStr(ARule.MaxLength), '');
  GridValid.Cells[VC_MINVAL, ARow] :=
    IfThen(ARule.HasMin, FloatToStr(ARule.MinValue), '');
  GridValid.Cells[VC_MAXVAL, ARow] :=
    IfThen(ARule.HasMax, FloatToStr(ARule.MaxValue), '');
end;

{ Reads the detail panel. An empty value edit means "no limit". }
function TFEStepValidation.ReadRule(out ARule: TFEValidationRule;
  out AError: string): Boolean;

  function ReadLimit(AEdit: TEdit; const AName: string; out AHas: Boolean;
    out AValue: Extended): Boolean;
  begin
    AValue := 0;
    AHas   := Trim(AEdit.Text) <> '';
    Result := not AHas or TryStrToFloat(Trim(AEdit.Text), AValue);
    if not Result then
    begin
      AHas   := False;
      AError := Format('%s: "%s" não é um número.', [AName, AEdit.Text]);
    end;
  end;

begin
  AError := '';
  ARule  := Default(TFEValidationRule);
  ARule.Required  := ChkRequired.Checked;
  ARule.MinLength := SpinMinLen.Value;
  ARule.MaxLength := SpinMaxLen.Value;
  Result := ReadLimit(EdtMinVal, 'Valor mínimo', ARule.HasMin, ARule.MinValue)
    and ReadLimit(EdtMaxVal, 'Valor máximo', ARule.HasMax, ARule.MaxValue);
  if not Result then Exit;
  if ARule.HasMin and ARule.HasMax and (ARule.MinValue > ARule.MaxValue) then
    AError := 'O valor mínimo é maior que o máximo.'
  else if (ARule.MaxLength > 0) and (ARule.MinLength > ARule.MaxLength) then
    AError := 'O tamanho mínimo é maior que o máximo.';
  Result := AError = '';
end;

procedure TFEStepValidation.LoadRowDetails(ARow: Integer);
var
  QI, FI, Current: Integer;
  V: TFEValidationRule;
  IsText, IsNumber: Boolean;
begin
  if not RowToQueryField(ARow, QI, FI) then Exit;
  V        := FModel.GetQuery(QI).Fields[FI].ValidationRule;
  IsText   := FModel.GetQuery(QI).Fields[FI].FieldKind in [fkString, fkMemo];
  IsNumber := FModel.GetQuery(QI).Fields[FI].FieldKind in FE_NUMBER_KINDS;

  { No live grid update from a half-loaded panel. }
  Current     := FCurrentRow;
  FCurrentRow := -1;
  try
    ChkRequired.Checked := V.Required;
    SpinMinLen.Value    := V.MinLength;
    SpinMaxLen.Value    := V.MaxLength;
    EdtMinVal.Text      := IfThen(V.HasMin, FloatToStr(V.MinValue), '');
    EdtMaxVal.Text      := IfThen(V.HasMax, FloatToStr(V.MaxValue), '');
    SpinMinLen.Enabled  := IsText;
    SpinMaxLen.Enabled  := IsText;
    EdtMinVal.Enabled   := IsNumber;
    EdtMaxVal.Enabled   := IsNumber;
  finally
    FCurrentRow := Current;
  end;
  ShowNote;
end;

procedure TFEStepValidation.ShowNote;
var
  QI, FI: Integer;
  FM: TFEFieldMapping;
  Error: string;
begin
  LblNote.Caption := '';
  if not RowToQueryField(FCurrentRow, QI, FI) then Exit;
  FM := FModel.GetQuery(QI).Fields[FI];
  if ReadRule(FM.ValidationRule, Error) then
    LblNote.Caption := TFEValidationBuilder.RuleNote(FM, FModel.Mode)
  else
    LblNote.Caption := Error;
end;

function TFEStepValidation.Problem: string;
var
  Rule: TFEValidationRule;
begin
  Result := '';
  if FCurrentRow >= 1 then ReadRule(Rule, Result);
end;

procedure TFEStepValidation.SaveRowDetails(ARow: Integer);
var
  QI, FI: Integer;
  QConf: TFEQueryConfig;
  Rule: TFEValidationRule;
  Error: string;
begin
  if not RowToQueryField(ARow, QI, FI) then Exit;
  if not ReadRule(Rule, Error) then Exit;
  QConf := FModel.GetQuery(QI);
  QConf.Fields[FI].ValidationRule := Rule;
  FModel.SetQuery(QI, QConf);
  ShowRule(ARow, Rule);
end;

procedure TFEStepValidation.DetailChanged(Sender: TObject);
var
  Rule: TFEValidationRule;
  Error: string;
begin
  if (FCurrentRow >= 1) and ReadRule(Rule, Error) then
    ShowRule(FCurrentRow, Rule);
  if FCurrentRow >= 1 then ShowNote;
end;

procedure TFEStepValidation.SaveToModel;
begin
  if FCurrentRow >= 1 then
    SaveRowDetails(FCurrentRow);
end;

function TFEStepValidation.Validate: Boolean;
var
  Rule: TFEValidationRule;
  Error: string;
begin
  Result := True;
  if FCurrentRow < 1 then Exit;
  Result := ReadRule(Rule, Error);
  if Result then
    SaveToModel
  else
    MessageDlg('FormExpert', Error, mtWarning, [mbOK], 0);
end;

end.
