unit FE_RulesDialog;

{$mode objfpc}{$H+}

{ Editor for the suggestion rules of the user. Built in code, like the wizard
  form. }

interface

uses
  Classes, Forms, Controls, StdCtrls, ExtCtrls, Grids, FE_Types,
  FE_SuggestionRules;

type
  TFERulesDialog = class(TForm)
  private
    FGrid: TStringGrid;

    function  AddButton(AParent: TWinControl; const ACaption: string;
      ALeft: Integer; AClick: TNotifyEvent): TButton;
    procedure AddClick(Sender: TObject);
    procedure DeleteClick(Sender: TObject);
    procedure UpClick(Sender: TObject);
    procedure DownClick(Sender: TObject);
    procedure MoveRow(ADelta: Integer);
    procedure SetRules(const ARules: TFESuggestionRules);
    { AError names the first rule that is not valid. }
    function  GetRules(out ARules: TFESuggestionRules;
      out AError: string): Boolean;
  public
    constructor CreateNew(AOwner: TComponent; Num: Integer = 0); override;

    { True if the user confirmed; ARules then has the new rules. }
    class function Edit(var ARules: TFESuggestionRules): Boolean;
  end;

implementation

uses
  SysUtils, Dialogs, FE_FieldMapper;

const
  RC_NAME   = 0;
  RC_KIND   = 1;
  RC_SIZE   = 2;
  RC_AWARE  = 3;
  RC_PLAIN  = 4;
  RC_VALUES = 5;

  ANY_KIND = 'Qualquer';

constructor TFERulesDialog.CreateNew(AOwner: TComponent; Num: Integer);
const
  Titles: array[0..5] of string = ('Nome do campo', 'Tipo', 'Tamanho',
    'Data-aware', 'Controle comum', 'Valores Sim;Não');
  Widths: array[0..5] of Integer = (150, 120, 70, 140, 130, 110);
var
  I: Integer;
  K: TFEFieldKind;
  Info: TLabel;
  Bottom: TPanel;
  Btn: TButton;
begin
  inherited CreateNew(AOwner, Num);
  Caption  := 'Regras de sugestão';
  Position := poOwnerFormCenter;
  SetBounds(0, 0, 760, 380);
  Constraints.MinWidth  := 620;
  Constraints.MinHeight := 260;

  Info := TLabel.Create(Self);
  Info.Parent   := Self;
  Info.Align    := alTop;
  Info.AutoSize := False;
  Info.WordWrap := True;
  Info.Height   := 54;
  Info.BorderSpacing.Around := 10;
  Info.Caption  := 'Vale a primeira regra que servir ao campo. No nome, use * ' +
    'e ; (ex.: IND_*;FL_*). Deixe em branco o que não importa. As regras valem ' +
    'para todos os projetos e não mudam componentes que você já escolheu.';

  Bottom := TPanel.Create(Self);
  Bottom.Parent     := Self;
  Bottom.Align      := alBottom;
  Bottom.Height     := 48;
  Bottom.BevelOuter := bvNone;
  AddButton(Bottom, 'Adicionar', 10, @AddClick);
  AddButton(Bottom, 'Remover', 108, @DeleteClick);
  AddButton(Bottom, 'Subir', 206, @UpClick);
  AddButton(Bottom, 'Descer', 304, @DownClick);
  Btn := AddButton(Bottom, 'OK', Bottom.ClientWidth - 200, nil);
  Btn.Anchors := [akTop, akRight];
  Btn.ModalResult := mrOK;
  Btn := AddButton(Bottom, 'Cancelar', Bottom.ClientWidth - 102, nil);
  Btn.Anchors := [akTop, akRight];
  Btn.Cancel := True;
  Btn.ModalResult := mrCancel;

  FGrid := TStringGrid.Create(Self);
  FGrid.Parent    := Self;
  FGrid.Align     := alClient;
  FGrid.FixedCols := 0;
  FGrid.Options   := FGrid.Options + [goEditing, goAlwaysShowEditor, goTabs] -
    [goRangeSelect];
  for I := 0 to High(Titles) do
    with FGrid.Columns.Add do
    begin
      Title.Caption := Titles[I];
      Width := Widths[I];
    end;
  FGrid.Columns[RC_KIND].ButtonStyle := cbsPickList;
  FGrid.Columns[RC_KIND].PickList.Add(ANY_KIND);
  for K := Low(TFEFieldKind) to High(TFEFieldKind) do
    FGrid.Columns[RC_KIND].PickList.Add(TFEFieldMapper.KindCaption(K));
  FGrid.RowCount := 1;
end;

function TFERulesDialog.AddButton(AParent: TWinControl; const ACaption: string;
  ALeft: Integer; AClick: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent  := AParent;
  Result.Caption := ACaption;
  Result.OnClick := AClick;
  Result.SetBounds(ALeft, 10, 92, 28);
end;

procedure TFERulesDialog.AddClick(Sender: TObject);
begin
  FGrid.RowCount := FGrid.RowCount + 1;
  FGrid.Rows[FGrid.RowCount - 1].Clear;
  FGrid.Cells[RC_KIND, FGrid.RowCount - 1] := ANY_KIND;
  FGrid.Row := FGrid.RowCount - 1;
  FGrid.Col := RC_NAME;
  if FGrid.CanSetFocus then FGrid.SetFocus;
end;

procedure TFERulesDialog.DeleteClick(Sender: TObject);
begin
  if FGrid.Row >= 1 then
    FGrid.DeleteRow(FGrid.Row);
end;

procedure TFERulesDialog.UpClick(Sender: TObject);
begin
  MoveRow(-1);
end;

procedure TFERulesDialog.DownClick(Sender: TObject);
begin
  MoveRow(1);
end;

procedure TFERulesDialog.MoveRow(ADelta: Integer);
var
  R: Integer;
begin
  R := FGrid.Row;
  if (R < 1) or (R + ADelta < 1) or (R + ADelta >= FGrid.RowCount) then Exit;
  FGrid.EditorMode := False;   // stores what is being typed
  FGrid.ExchangeColRow(False, R, R + ADelta);
  FGrid.Row := R + ADelta;
end;

procedure TFERulesDialog.SetRules(const ARules: TFESuggestionRules);
var
  I: Integer;
begin
  FGrid.RowCount := Length(ARules) + 1;
  for I := 0 to High(ARules) do
    with ARules[I] do
    begin
      FGrid.Cells[RC_NAME, I + 1] := NameMask;
      if AnyKind then
        FGrid.Cells[RC_KIND, I + 1] := ANY_KIND
      else
        FGrid.Cells[RC_KIND, I + 1] := TFEFieldMapper.KindCaption(Kind);
      if Size > 0 then
        FGrid.Cells[RC_SIZE, I + 1] := IntToStr(Size);
      FGrid.Cells[RC_AWARE,  I + 1] := DataAwareClass;
      FGrid.Cells[RC_PLAIN,  I + 1] := StandardClass;
      FGrid.Cells[RC_VALUES, I + 1] := CheckValues;
    end;
end;

function TFERulesDialog.GetRules(out ARules: TFESuggestionRules;
  out AError: string): Boolean;
var
  I, N: Integer;
  K: TFEFieldKind;
  Rule: TFESuggestionRule;
  Kind, Size: string;
begin
  ARules := nil;
  AError := '';
  FGrid.EditorMode := False;
  for I := 1 to FGrid.RowCount - 1 do
  begin
    Kind := Trim(FGrid.Cells[RC_KIND, I]);
    Size := Trim(FGrid.Cells[RC_SIZE, I]);
    Rule := Default(TFESuggestionRule);
    Rule.NameMask       := Trim(FGrid.Cells[RC_NAME, I]);
    Rule.DataAwareClass := Trim(FGrid.Cells[RC_AWARE, I]);
    Rule.StandardClass  := Trim(FGrid.Cells[RC_PLAIN, I]);
    Rule.CheckValues    := Trim(FGrid.Cells[RC_VALUES, I]);
    Rule.AnyKind := (Kind = '') or SameText(Kind, ANY_KIND);
    { A row that was added and not filled in. }
    if Rule.AnyKind and (Rule.NameMask + Rule.DataAwareClass +
         Rule.StandardClass + Rule.CheckValues + Size = '') then Continue;

    if not Rule.AnyKind then
    begin
      AError := 'o tipo não existe';
      for K := Low(TFEFieldKind) to High(TFEFieldKind) do
        if SameText(TFEFieldMapper.KindCaption(K), Kind) then
        begin
          Rule.Kind := K;
          AError    := '';
        end;
    end;
    if (AError = '') and (Size <> '') and not TryStrToInt(Size, Rule.Size) then
      AError := 'o tamanho não é um número';
    if AError = '' then
      AError := TFERuleBook.Problem(Rule);
    if AError <> '' then
    begin
      AError := Format('Linha %d: %s.', [I, AError]);
      FGrid.Row := I;
      Exit(False);
    end;
    N := Length(ARules);
    SetLength(ARules, N + 1);
    ARules[N] := Rule;
  end;
  Result := True;
end;

class function TFERulesDialog.Edit(var ARules: TFESuggestionRules): Boolean;
var
  F: TFERulesDialog;
  New: TFESuggestionRules;
  Error: string;
begin
  F := TFERulesDialog.CreateNew(Screen.ActiveCustomForm);
  try
    F.SetRules(ARules);
    repeat
      Result := F.ShowModal = mrOK;
      if not Result then Exit;
      if F.GetRules(New, Error) then Break;
      MessageDlg('FormExpert', Error, mtWarning, [mbOK], 0);
    until False;
    ARules := New;
  finally
    F.Free;
  end;
end;

end.
