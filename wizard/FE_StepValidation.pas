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
    procedure GridSelectCell(Sender: TObject; ACol, ARow: Integer;
      var CanSelect: Boolean);
    procedure DetailChanged(Sender: TObject);
    procedure LoadRowDetails(ARow: Integer);
    procedure SaveRowDetails(ARow: Integer);
    function  RowToQueryField(ARow: Integer; out QIdx, FIdx: Integer): Boolean;
  public
    constructor Create(AOwner: TComponent); override;

    { Call once after Create to bind the model. }
    procedure Init(AModel: TFEWizardModel);
    { Re-populate the grid (call when entering step 5). }
    procedure LoadFromModel;
    procedure SaveToModel;
    function  Validate: Boolean;
  end;

const
  VC_FIELD    = 0;
  VC_REQUIRED = 1;
  VC_MINLEN   = 2;
  VC_MAXLEN   = 3;

implementation

{$R *.lfm}

uses
  StrUtils;

constructor TFEStepValidation.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCurrentRow := -1;
  InitGrid;
  GridValid.OnSelectCell := @GridSelectCell;
  ChkRequired.OnChange   := @DetailChanged;
  SpinMinLen.OnChange    := @DetailChanged;
  SpinMaxLen.OnChange    := @DetailChanged;
end;

procedure TFEStepValidation.InitGrid;
begin
  GridValid.ColWidths[VC_FIELD]    := 140;
  GridValid.ColWidths[VC_REQUIRED] := 80;
  GridValid.ColWidths[VC_MINLEN]   := 80;
  GridValid.ColWidths[VC_MAXLEN]   := 80;
  GridValid.Cells[VC_FIELD,    0] := 'Campo';
  GridValid.Cells[VC_REQUIRED, 0] := 'Obrigatório';
  GridValid.Cells[VC_MINLEN,   0] := 'Min. tam.';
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
  GridValid.RowCount := Max(FModel.TotalFieldCount + 1, 2);
  Row := 1;
  for QI := 0 to FModel.QueryCount - 1 do
    for FI := 0 to High(FModel.GetQuery(QI).Fields) do
    begin
      FM := FModel.GetQuery(QI).Fields[FI];
      GridValid.Cells[VC_FIELD,    Row] := FM.FieldName;
      GridValid.Cells[VC_REQUIRED, Row] := IfThen(FM.ValidationRule.Required, 'Sim', 'Não');
      GridValid.Cells[VC_MINLEN,   Row] := IntToStr(FM.ValidationRule.MinLength);
      GridValid.Cells[VC_MAXLEN,   Row] := IntToStr(FM.ValidationRule.MaxLength);
      Inc(Row);
    end;
end;

procedure TFEStepValidation.LoadFromModel;
begin
  FCurrentRow := -1;
  FillGrid;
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
    if FCurrentRow >= 1 then SaveRowDetails(FCurrentRow);
    FCurrentRow := ARow;
    LoadRowDetails(ARow);
  end;
end;

procedure TFEStepValidation.LoadRowDetails(ARow: Integer);
var
  QI, FI: Integer;
  V: TFEValidationRule;
begin
  if not RowToQueryField(ARow, QI, FI) then Exit;
  V := FModel.GetQuery(QI).Fields[FI].ValidationRule;
  ChkRequired.Checked := V.Required;
  SpinMinLen.Value    := V.MinLength;
  SpinMaxLen.Value    := V.MaxLength;
  EdtMinVal.Text      := FloatToStr(V.MinValue);
  EdtMaxVal.Text      := FloatToStr(V.MaxValue);
end;

procedure TFEStepValidation.SaveRowDetails(ARow: Integer);
var
  QI, FI: Integer;
  QConf: TFEQueryConfig;
begin
  if not RowToQueryField(ARow, QI, FI) then Exit;
  QConf := FModel.GetQuery(QI);
  with QConf.Fields[FI].ValidationRule do
  begin
    Required  := ChkRequired.Checked;
    MinLength := SpinMinLen.Value;
    MaxLength := SpinMaxLen.Value;
    try MinValue := StrToFloat(EdtMinVal.Text) except MinValue := 0; end;
    try MaxValue := StrToFloat(EdtMaxVal.Text) except MaxValue := 0; end;
  end;
  FModel.SetQuery(QI, QConf);
  GridValid.Cells[VC_REQUIRED, ARow] :=
    IfThen(QConf.Fields[FI].ValidationRule.Required, 'Sim', 'Não');
end;

procedure TFEStepValidation.DetailChanged(Sender: TObject);
begin
  if FCurrentRow >= 1 then
    GridValid.Cells[VC_REQUIRED, FCurrentRow] :=
      IfThen(ChkRequired.Checked, 'Sim', 'Não');
end;

procedure TFEStepValidation.SaveToModel;
begin
  if FCurrentRow >= 1 then
    SaveRowDetails(FCurrentRow);
end;

function TFEStepValidation.Validate: Boolean;
begin
  SaveToModel;
  Result := True;
end;

end.
