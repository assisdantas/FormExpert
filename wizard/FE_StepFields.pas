unit FE_StepFields;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Grids,
  FE_Types, FE_WizardModel, Math;

type
  { Step 3 — map each field to a component.
    Top half: TStringGrid listing all fields.
    Bottom half: editing panel for the selected row. }
  TFEStepFields = class(TFrame)
    GridFields:   TStringGrid;
    PanDetail:    TPanel;
    LblDetail:    TLabel;
    LblComp:      TLabel;
    CmbComponent: TComboBox;
    LblLbl:       TLabel;
    EdtLabel:     TEdit;
    LblHint:      TLabel;
    EdtHint:      TEdit;
    LblTab:       TLabel;
    EdtTab:       TEdit;
    LblGroup:     TLabel;
    EdtGroup:     TEdit;
    LblTabInfo:   TLabel;
    LblGroupInfo: TLabel;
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
    { Re-populate the grid (call when entering step 3). }
    procedure Refresh;
    procedure SaveToModel;
    function  Validate: Boolean;
  end;

const
  COL_FIELD = 0;
  COL_TYPE  = 1;
  COL_SUGE  = 2;
  COL_COMP  = 3;

implementation

{$R *.lfm}

uses
  FE_FieldMapper;

constructor TFEStepFields.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCurrentRow := -1;
  InitGrid;
  GridFields.OnSelectCell   := @GridSelectCell;
  CmbComponent.OnChange     := @DetailChanged;
end;

procedure TFEStepFields.InitGrid;
begin
  GridFields.ColWidths[COL_FIELD] := 200;
  GridFields.ColWidths[COL_TYPE]  := 110;
  GridFields.ColWidths[COL_SUGE]  := 150;
  GridFields.ColWidths[COL_COMP]  := 150;
  GridFields.Cells[COL_FIELD, 0] := 'Campo';
  GridFields.Cells[COL_TYPE,  0] := 'Tipo';
  GridFields.Cells[COL_SUGE,  0] := 'Sugestão';
  GridFields.Cells[COL_COMP,  0] := 'Componente a usar';
end;

procedure TFEStepFields.Init(AModel: TFEWizardModel);
begin
  FModel := AModel;
end;

procedure TFEStepFields.FillGrid;
var
  QI, FI, Row: Integer;
  QConf: TFEQueryConfig;
begin
  GridFields.RowCount := Max(FModel.TotalFieldCount + 1, 2);
  Row := 1;
  for QI := 0 to FModel.QueryCount - 1 do
  begin
    QConf := FModel.GetQuery(QI);
    for FI := 0 to High(QConf.Fields) do
    begin
      if FModel.QueryCount > 1 then
        GridFields.Cells[COL_FIELD, Row] :=
          QConf.QueryComponentName + '.' + QConf.Fields[FI].FieldName
      else
        GridFields.Cells[COL_FIELD, Row] := QConf.Fields[FI].FieldName;
      GridFields.Cells[COL_TYPE,  Row] := 
        TFEFieldMapper.KindCaption(QConf.Fields[FI].FieldKind);
      GridFields.Cells[COL_SUGE,  Row] := QConf.Fields[FI].SuggestedClass;
      GridFields.Cells[COL_COMP,  Row] := QConf.Fields[FI].ComponentClass;
      Inc(Row);
    end;
  end;
end;

procedure TFEStepFields.Refresh;
begin
  FCurrentRow := -1;   // the grid may select cells while it is filled
  FillGrid;
  { Row 1 is selected from the start, so OnSelectCell does not fire for it. }
  GridFields.Row := 1;
  FCurrentRow := 1;
  LoadRowDetails(1);
end;

procedure TFEStepFields.GridSelectCell(Sender: TObject; ACol, ARow: Integer;
  var CanSelect: Boolean);
begin
  CanSelect := True;
  if ARow < 1 then Exit;
  if FCurrentRow <> ARow then
  begin
    if FCurrentRow >= 1 then
      SaveRowDetails(FCurrentRow);
    FCurrentRow := ARow;
    LoadRowDetails(ARow);
  end;
end;

function TFEStepFields.RowToQueryField(ARow: Integer;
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
        QIdx   := QI;
        FIdx   := FI;
        Result := True;
        Exit;
      end;
      Inc(R);
    end;
end;

procedure TFEStepFields.LoadRowDetails(ARow: Integer);
var
  QI, FI: Integer;
  QConf: TFEQueryConfig;
  FM: TFEFieldMapping;
begin
  if not RowToQueryField(ARow, QI, FI) then Exit;
  QConf := FModel.GetQuery(QI);
  FM    := QConf.Fields[FI];

  TFEFieldMapper.KindToAlternatives(FM.FieldKind, FModel.Mode, CmbComponent.Items);
  CmbComponent.Text := FM.ComponentClass;

  EdtLabel.Text := FM.LabelCaption;
  EdtHint.Text  := FM.Hint;
  EdtTab.Text   := FM.TabName;
  EdtGroup.Text := FM.GroupName;
end;

procedure TFEStepFields.SaveRowDetails(ARow: Integer);
var
  QI, FI: Integer;
  QConf: TFEQueryConfig;
  FM: TFEFieldMapping;
begin
  if not RowToQueryField(ARow, QI, FI) then Exit;
  QConf := FModel.GetQuery(QI);
  FM    := QConf.Fields[FI];

  FM.ComponentClass := Trim(CmbComponent.Text);
  if FM.ComponentClass = '' then
    FM.ComponentClass := FM.SuggestedClass;
  FM.UserOverridden := FM.ComponentClass <> FM.SuggestedClass;
  FM.LabelCaption   := EdtLabel.Text;
  FM.Hint           := EdtHint.Text;
  FM.TabName        := EdtTab.Text;
  FM.GroupName      := EdtGroup.Text;

  QConf.Fields[FI] := FM;
  FModel.SetQuery(QI, QConf);
  GridFields.Cells[COL_COMP, ARow] := FM.ComponentClass;
end;

procedure TFEStepFields.DetailChanged(Sender: TObject);
begin
  if FCurrentRow >= 1 then
    GridFields.Cells[COL_COMP, FCurrentRow] := CmbComponent.Text;
end;

procedure TFEStepFields.SaveToModel;
begin
  if FCurrentRow >= 1 then
    SaveRowDetails(FCurrentRow);
end;

function TFEStepFields.Validate: Boolean;
begin
  SaveToModel;
  Result := FModel.TotalFieldCount > 0;
end;

end.
