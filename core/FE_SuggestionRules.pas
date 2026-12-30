unit FE_SuggestionRules;

{$mode objfpc}{$H+}

{ Rules of the user for the component of a field, e.g. "a text of 1 character is a
  check box with the values S and N". They belong to the user, not to a project,
  and are kept in the configuration folder of the IDE. }

interface

uses
  SysUtils, FE_Types;

type
  TFESuggestionRule = record
    NameMask:       string;    // "IND_*;FL_*"; '' = any name
    AnyKind:        Boolean;
    Kind:           TFEFieldKind;
    Size:           Integer;   // number of characters; 0 = any
    DataAwareClass: string;    // '' = the default of the mode
    StandardClass:  string;
    CheckValues:    string;    // "S;N"; '' = the default of the type
  end;

  TFESuggestionRules = array of TFESuggestionRule;

  EFERulesError = class(Exception);

  TFERuleBook = class
  public
    { The first rule for that field that names a component for AMode, or -1. }
    class function Find(const ARules: TFESuggestionRules;
      const AMapping: TFEFieldMapping; AMode: TFEComponentMode): Integer;

    { What is wrong with the rule, for the user, or ''. }
    class function Problem(const ARule: TFESuggestionRule): string;

    class function ToJson(const ARules: TFESuggestionRules): string;
    { Raises EFERulesError if AJson is not a list of valid rules. }
    class function FromJson(const AJson: string): TFESuggestionRules;

    { No rules if the file does not exist. }
    class function LoadFromFile(const AFileName: string): TFESuggestionRules;
    class procedure SaveToFile(const ARules: TFESuggestionRules;
      const AFileName: string);
  end;

{ Splits "S;N". False unless there are two different values. }
function SplitCheckValues(const AText: string; out AChecked,
  AUnchecked: string): Boolean;

implementation

uses
  Classes, Masks, fpjson, jsonparser, FE_FieldMapper;

function SplitCheckValues(const AText: string; out AChecked,
  AUnchecked: string): Boolean;
var
  P: Integer;
begin
  P := Pos(';', AText);
  AChecked   := Trim(Copy(AText, 1, P - 1));
  AUnchecked := Trim(Copy(AText, P + 1, MaxInt));
  Result := (P > 0) and (Pos(';', AUnchecked) = 0) and
    not SameText(AChecked, AUnchecked);
end;

class function TFERuleBook.Find(const ARules: TFESuggestionRules;
  const AMapping: TFEFieldMapping; AMode: TFEComponentMode): Integer;
var
  I: Integer;
begin
  for I := 0 to High(ARules) do
    with ARules[I] do
    begin
      if (AMode = cmDataAware) and (DataAwareClass = '') then Continue;
      if (AMode = cmStandard) and (StandardClass = '') then Continue;
      if not AnyKind and (Kind <> AMapping.FieldKind) then Continue;
      if (Size > 0) and (Size <> AMapping.Source.MaxLength) then Continue;
      if (Trim(NameMask) <> '') and
         not MatchesMaskList(AMapping.FieldName, Trim(NameMask)) then Continue;
      Exit(I);
    end;
  Result := -1;
end;

class function TFERuleBook.Problem(const ARule: TFESuggestionRule): string;

  function BadClass(const AClass: string): Boolean;
  begin
    Result := (AClass <> '') and not IsValidIdent(AClass);
  end;

var
  A, B: string;
begin
  Result := '';
  if (Trim(ARule.NameMask) = '') and ARule.AnyKind and (ARule.Size = 0) then
    Exit('informe o nome, o tipo ou o tamanho do campo');
  if (ARule.DataAwareClass = '') and (ARule.StandardClass = '') then
    Exit('informe ao menos um componente');
  if BadClass(ARule.DataAwareClass) or BadClass(ARule.StandardClass) then
    Exit('o nome do componente não é válido');
  if ARule.Size < 0 then
    Exit('o tamanho não pode ser negativo');
  if (ARule.CheckValues <> '') and not SplitCheckValues(ARule.CheckValues, A, B) then
    Exit('escreva os valores como S;N');
  try
    MatchesMaskList('X', Trim(ARule.NameMask));
  except
    on E: Exception do
      Result := 'a máscara do nome não é válida';
  end;
end;

class function TFERuleBook.ToJson(const ARules: TFESuggestionRules): string;
var
  Root: TJSONObject;
  List: TJSONArray;
  Item: TJSONObject;
  I: Integer;
begin
  List := TJSONArray.Create;
  Root := TJSONObject.Create(['rules', List]);
  try
    for I := 0 to High(ARules) do
      with ARules[I] do
      begin
        Item := TJSONObject.Create([
          'name',        NameMask,
          'size',        Size,
          'dataAware',   DataAwareClass,
          'standard',    StandardClass,
          'checkValues', CheckValues
        ]);
        if not AnyKind then
          Item.Add('kind', TFEFieldMapper.KindId(Kind));
        List.Add(Item);
      end;
    Result := Root.FormatJSON;
  finally
    Root.Free;
  end;
end;

class function TFERuleBook.FromJson(const AJson: string): TFESuggestionRules;
var
  Data: TJSONData;
  List: TJSONArray;
  Item: TJSONObject;
  I: Integer;
  Error: string;
begin
  Result := nil;
  Data   := nil;
  try
    try
      Data := GetJSON(AJson);
      if not (Data is TJSONObject) then
        raise EFERulesError.Create('o arquivo não contém regras');
      List := TJSONObject(Data).Arrays['rules'];
      SetLength(Result, List.Count);
      for I := 0 to List.Count - 1 do
      begin
        Item := List.Objects[I];
        Result[I].NameMask       := Item.Get('name', '');
        Result[I].AnyKind        := Item.Find('kind') = nil;
        Result[I].Kind           := TFEFieldMapper.KindOfId(Item.Get('kind', ''));
        Result[I].Size           := Item.Get('size', 0);
        Result[I].DataAwareClass := Item.Get('dataAware', '');
        Result[I].StandardClass  := Item.Get('standard', '');
        Result[I].CheckValues    := Item.Get('checkValues', '');
        Error := Problem(Result[I]);
        if Error <> '' then
          raise EFERulesError.CreateFmt('regra %d: %s', [I + 1, Error]);
      end;
    except
      on E: EFERulesError do raise;
      on E: Exception do
        raise EFERulesError.Create(E.Message);
    end;
  finally
    Data.Free;
  end;
end;

class function TFERuleBook.LoadFromFile(const AFileName: string): TFESuggestionRules;
var
  SL: TStringList;
begin
  if not FileExists(AFileName) then Exit(nil);
  SL := TStringList.Create;
  try
    SL.LoadFromFile(AFileName);
    Result := FromJson(SL.Text);
  finally
    SL.Free;
  end;
end;

class procedure TFERuleBook.SaveToFile(const ARules: TFESuggestionRules;
  const AFileName: string);
var
  SL: TStringList;
begin
  SL := TStringList.Create;
  try
    SL.Text := ToJson(ARules);
    SL.SaveToFile(AFileName);
  finally
    SL.Free;
  end;
end;

end.
