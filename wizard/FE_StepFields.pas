unit FE_StepFields;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Grids,
  LCLType, FE_Types, FE_WizardModel, Math;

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
    ChkReadOnly:  TCheckBox;
    BtnUp:        TButton;
    BtnDown:      TButton;
    BtnAll:       TButton;
    BtnNone:      TButton;
    BtnOptions:   TButton;
    BtnRules:     TButton;
  private
    FModel:      TFEWizardModel;
    FRoot:       TComponent;
    FCurrentRow: Integer;

    procedure InitGrid;
    procedure FillGrid;
    procedure GridSelectCell(Sender: TObject; ACol, ARow: Integer;
      var CanSelect: Boolean);
    procedure GridDrawCell(Sender: TObject; ACol, ARow: Integer; ARect: TRect;
      AState: TGridDrawState);
    procedure GridMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure GridKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure DetailChanged(Sender: TObject);
    procedure MoveClick(Sender: TObject);
    procedure MarkAllClick(Sender: TObject);
    procedure OptionsClick(Sender: TObject);
    procedure RulesClick(Sender: TObject);
    procedure UpdateOptionsButton;
    procedure SetWanted(ARow: Integer; AWanted: Boolean);
    procedure UpdateMoveButtons;
    { Fills the grid again and selects ARow. }
    procedure ShowRow(ARow: Integer);
    procedure LoadRowDetails(ARow: Integer);
    procedure SaveRowDetails(ARow: Integer);
    function  RowToQueryField(ARow: Integer; out QIdx, FIdx: Integer): Boolean;
  public
    constructor Create(AOwner: TComponent); override;

    { Call once after Create to bind the model. }
    procedure Init(AModel: TFEWizardModel; AFormRoot: TComponent);
    { Re-populate the grid (call when entering step 3). }
    procedure Refresh;
    procedure SaveToModel;
    function  Validate: Boolean;
  end;

const
  COL_WANT  = 0;   // Objects: 1 = generate the field
  COL_FIELD = 1;
  COL_TYPE  = 2;
  COL_SUGE  = 3;
  COL_COMP  = 4;

implementation

{$R *.lfm}

uses
  Types, Dialogs, StrUtils, Themes, FE_FieldMapper,
  FE_SuggestionRules, FE_FieldOptions, FE_RulesDialog;

{ "Texto (calculado, oculto)" }
function TypeCaption(const AMapping: TFEFieldMapping): string;
var
  Notes: string;
begin
  case AMapping.Source.Origin of
    foCalculated: Notes := 'calculado';
    foLookup:     Notes := 'lookup';
  else
    Notes := '';
  end;
  if AMapping.Source.Hidden then
    Notes := Notes + IfThen(Notes <> '', ', ', '') + 'oculto';
  Result := TFEFieldMapper.KindCaption(AMapping.FieldKind) +
    IfThen(Notes <> '', ' (' + Notes + ')', '');
end;

constructor TFEStepFields.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCurrentRow := -1;
  InitGrid;
  GridFields.OnSelectCell   := @GridSelectCell;
  GridFields.OnDrawCell     := @GridDrawCell;
  GridFields.OnMouseDown    := @GridMouseDown;
  GridFields.OnKeyDown      := @GridKeyDown;
  CmbComponent.OnChange     := @DetailChanged;
  BtnUp.OnClick             := @MoveClick;
  BtnDown.OnClick           := @MoveClick;
  BtnAll.OnClick            := @MarkAllClick;
  BtnNone.OnClick           := @MarkAllClick;
  BtnOptions.OnClick        := @OptionsClick;
  BtnRules.OnClick          := @RulesClick;
end;

procedure TFEStepFields.InitGrid;
begin
  GridFields.ColWidths[COL_WANT]  := 50;
  GridFields.ColWidths[COL_FIELD] := 180;
  GridFields.ColWidths[COL_TYPE]  := 160;
  GridFields.Cells[COL_WANT,  0] := 'Gerar';
  GridFields.ColWidths[COL_SUGE]  := 150;
  GridFields.ColWidths[COL_COMP]  := 150;
  GridFields.Cells[COL_FIELD, 0] := 'Campo';
  GridFields.Cells[COL_TYPE,  0] := 'Tipo';
  GridFields.Cells[COL_SUGE,  0] := 'Sugestão';
  GridFields.Cells[COL_COMP,  0] := 'Componente a usar';
end;

procedure TFEStepFields.Init(AModel: TFEWizardModel; AFormRoot: TComponent);
begin
  FModel := AModel;
  FRoot  := AFormRoot;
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
      GridFields.Objects[COL_WANT, Row] :=
        TObject(PtrUInt(Ord(not QConf.Fields[FI].Excluded)));
      GridFields.Cells[COL_TYPE,  Row] := TypeCaption(QConf.Fields[FI]);
      GridFields.Cells[COL_SUGE,  Row] := QConf.Fields[FI].SuggestedClass;
      GridFields.Cells[COL_COMP,  Row] := QConf.Fields[FI].ComponentClass;
      Inc(Row);
    end;
  end;
end;

procedure TFEStepFields.Refresh;
begin
  ShowRow(1);
end;

procedure TFEStepFields.ShowRow(ARow: Integer);
begin
  FCurrentRow := -1;   // the grid may select cells while it is filled
  FillGrid;
  { OnSelectCell does not fire for a row that is selected already. }
  GridFields.Row := ARow;
  FCurrentRow := ARow;
  LoadRowDetails(ARow);
end;

procedure TFEStepFields.GridDrawCell(Sender: TObject; ACol, ARow: Integer;
  ARect: TRect; AState: TGridDrawState);
const
  Boxes: array[Boolean] of TThemedButton = (tbCheckBoxUncheckedNormal,
    tbCheckBoxCheckedNormal);
var
  Details: TThemedElementDetails;
  Size: TSize;
begin
  if (ACol <> COL_WANT) or (ARow < 1) then Exit;
  Details := ThemeServices.GetElementDetails(
    Boxes[GridFields.Objects[COL_WANT, ARow] <> nil]);
  Size := ThemeServices.GetDetailSize(Details);
  ARect.Left   := (ARect.Left + ARect.Right - Size.cx) div 2;
  ARect.Top    := (ARect.Top + ARect.Bottom - Size.cy) div 2;
  ARect.Right  := ARect.Left + Size.cx;
  ARect.Bottom := ARect.Top + Size.cy;
  ThemeServices.DrawElement(GridFields.Canvas.Handle, Details, ARect);
end;

procedure TFEStepFields.GridMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  Col, Row: Integer;
begin
  if Button <> mbLeft then Exit;
  GridFields.MouseToCell(X, Y, Col, Row);
  if (Col = COL_WANT) and (Row >= 1) then
    SetWanted(Row, GridFields.Objects[COL_WANT, Row] = nil);
end;

procedure TFEStepFields.GridKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if (Key = VK_SPACE) and (Shift = []) then
  begin
    SetWanted(GridFields.Row, GridFields.Objects[COL_WANT, GridFields.Row] = nil);
    Key := 0;
  end;
end;

procedure TFEStepFields.SetWanted(ARow: Integer; AWanted: Boolean);
var
  QI, FI: Integer;
  QConf: TFEQueryConfig;
begin
  if not RowToQueryField(ARow, QI, FI) then Exit;
  QConf := FModel.GetQuery(QI);
  QConf.Fields[FI].Excluded := not AWanted;
  FModel.SetQuery(QI, QConf);
  GridFields.Objects[COL_WANT, ARow] := TObject(PtrUInt(Ord(AWanted)));
  GridFields.InvalidateCell(COL_WANT, ARow);
end;

procedure TFEStepFields.MarkAllClick(Sender: TObject);
var
  Row: Integer;
begin
  for Row := 1 to FModel.TotalFieldCount do
    SetWanted(Row, Sender = BtnAll);
end;

procedure TFEStepFields.MoveClick(Sender: TObject);
var
  QI, FI, Delta: Integer;
begin
  if not RowToQueryField(FCurrentRow, QI, FI) then Exit;
  SaveRowDetails(FCurrentRow);
  Delta := IfThen(Sender = BtnUp, -1, 1);
  if FModel.MoveField(QI, FI, Delta) then
    ShowRow(FCurrentRow + Delta);
end;

procedure TFEStepFields.UpdateMoveButtons;
var
  QI, FI: Integer;
  Found: Boolean;
begin
  Found := RowToQueryField(FCurrentRow, QI, FI);
  BtnUp.Enabled   := Found and (FI > 0);
  BtnDown.Enabled := Found and (FI < High(FModel.GetQuery(QI).Fields));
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
  ChkReadOnly.Checked := FM.ReadOnly;
  UpdateMoveButtons;
  UpdateOptionsButton;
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
  FM.ReadOnly       := ChkReadOnly.Checked;

  QConf.Fields[FI] := FM;
  FModel.SetQuery(QI, QConf);
  GridFields.Cells[COL_COMP, ARow] := FM.ComponentClass;
end;

procedure TFEStepFields.DetailChanged(Sender: TObject);
begin
  if FCurrentRow >= 1 then
    GridFields.Cells[COL_COMP, FCurrentRow] := CmbComponent.Text;
  UpdateOptionsButton;
end;

procedure TFEStepFields.UpdateOptionsButton;
var
  QI, FI: Integer;
  FM: TFEFieldMapping;
begin
  BtnOptions.Enabled := False;
  if not RowToQueryField(FCurrentRow, QI, FI) then Exit;
  FM := FModel.GetQuery(QI).Fields[FI];
  FM.ComponentClass  := Trim(CmbComponent.Text);
  BtnOptions.Enabled := TFEFieldOptions.HasOptions(FM);
end;

procedure TFEStepFields.OptionsClick(Sender: TObject);
var
  QI, FI: Integer;
  QConf: TFEQueryConfig;
begin
  SaveToModel;
  if not RowToQueryField(FCurrentRow, QI, FI) then Exit;
  QConf := FModel.GetQuery(QI);
  if TFEFieldOptions.Edit(FModel, FRoot, QConf.Fields[FI]) then
    FModel.SetQuery(QI, QConf);
end;

procedure TFEStepFields.RulesClick(Sender: TObject);
var
  Rules: TFESuggestionRules;
begin
  SaveToModel;
  Rules := FModel.Rules;
  if not TFERulesDialog.Edit(Rules) then Exit;
  FModel.Rules := Rules;
  FModel.RefreshSuggestions;
  ShowRow(FCurrentRow);
  try
    TFERuleBook.SaveToFile(Rules, FModel.RulesFile);
  except
    on E: Exception do
      MessageDlg('FormExpert', 'As regras valem só até fechar o wizard, porque ' +
        'não foi possível gravá-las: ' + E.Message, mtWarning, [mbOK], 0);
  end;
end;

procedure TFEStepFields.SaveToModel;
begin
  if FCurrentRow >= 1 then
    SaveRowDetails(FCurrentRow);
end;

function TFEStepFields.Validate: Boolean;
begin
  SaveToModel;
  Result := FModel.TotalWantedCount > 0;
  if not Result then
    MessageDlg('FormExpert', 'Marque ao menos um campo na coluna "Gerar".',
      mtWarning, [mbOK], 0);
end;

end.
