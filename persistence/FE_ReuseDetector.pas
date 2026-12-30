unit FE_ReuseDetector;

{$mode objfpc}{$H+}

interface

uses
  Classes, FE_WizardModel;

type
  { Looks on the form for controls that already represent the fields of the
    model and fills TFEFieldMapping.ExistingComponentName, so that generating
    again keeps them (and whatever the user customised) instead of creating
    duplicates.

    Data-aware mode: a control bound to the same dataset and field, else one
    with the generated name but no binding.
    Standard mode: the control recorded for the field in ControlOwners, else one
    with the generated name (see ControlName) not recorded for another field. }
  TFEReuseDetector = class
  public
    { Name FormExpert gives to the control of a field: DBEditNOME. }
    class function ControlName(const AClassName, AFieldName: string): string;
    { Value of the field in TFEWizardModel.ControlOwners. }
    class function OwnerId(const AQuery, AFieldName: string): string;
    class procedure Detect(ARoot: TComponent; AModel: TFEWizardModel);
  end;

implementation

uses
  SysUtils, TypInfo, Controls, DB, FE_Types, FE_FieldMapper,
  FE_QueryInspector;

type
  { From the most to the least certain. Every field gets its chance at one level
    before any field tries the next: EditTEL_2 belongs to TEL_2, not to TEL. }
  TMatchLevel = (mlOwned, mlExactName, mlNumberedName);

class function TFEReuseDetector.ControlName(const AClassName,
  AFieldName: string): string;
var
  I: Integer;
begin
  Result := Copy(AClassName, 2, MaxInt);
  for I := 1 to Length(AFieldName) do
    if AFieldName[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_'] then
      Result := Result + AFieldName[I]
    else
      Result := Result + '_';
end;

class function TFEReuseDetector.OwnerId(const AQuery, AFieldName: string): string;
begin
  Result := AQuery + '/' + AFieldName;
end;

{ ABase itself or, at the numbered level, ABase_2, ABase_3..., the names given
  when the same field exists in more than one dataset. }
function NameMatches(const AName, ABase: string; ALevel: TMatchLevel): Boolean;
var
  N: Integer;
begin
  if ALevel = mlExactName then
    Result := SameText(AName, ABase)
  else
    Result := SameText(Copy(AName, 1, Length(ABase) + 1), ABase + '_') and
      TryStrToInt(Copy(AName, Length(ABase) + 2, MaxInt), N);
end;

function HasGeneratedName(AComp: TComponent; const AMapping: TFEFieldMapping;
  AMode: TFEComponentMode; ALevel: TMatchLevel): Boolean;
var
  Alternatives: TStringList;
  I: Integer;
begin
  Result := NameMatches(AComp.Name, TFEReuseDetector.ControlName(
    AMapping.ComponentClass, AMapping.FieldName), ALevel);
  if Result then Exit;
  Alternatives := TStringList.Create;
  try
    TFEFieldMapper.KindToAlternatives(AMapping.FieldKind, AMode, Alternatives);
    for I := 0 to Alternatives.Count - 1 do
      if NameMatches(AComp.Name, TFEReuseDetector.ControlName(
           Alternatives[I], AMapping.FieldName), ALevel) then
        Exit(True);
  finally
    Alternatives.Free;
  end;
end;

class procedure TFEReuseDetector.Detect(ARoot: TComponent;
  AModel: TFEWizardModel);
var
  Claimed: TFPList;

  { The dataset of the record may have been renamed or removed since; the record
    then says nothing. }
  function OwnedByOther(const AOwner: string): Boolean;
  begin
    Result := (AOwner <> '') and (TFEQueryInspector.FindByPath(ARoot,
      AModel.DataModules, Copy(AOwner, 1, Pos('/', AOwner) - 1)) <> nil);
  end;

  function Matches(AComp: TComponent; const AQConf: TFEQueryConfig;
    const AMapping: TFEFieldMapping; ALevel: TMatchLevel): Boolean;
  var
    BoundField, Owner: string;
    BoundSource: TObject;
  begin
    if AModel.Mode = cmStandard then
    begin
      Owner := AModel.ControlOwners.Values[AComp.Name];
      if ALevel = mlOwned then
        Result := SameText(Owner, TFEReuseDetector.OwnerId(
          AQConf.QueryComponentName, AMapping.FieldName))
      else
        Result := not OwnedByOther(Owner) and
          HasGeneratedName(AComp, AMapping, cmStandard, ALevel);
      Exit;
    end;

    Result := False;
    if not IsPublishedProp(AComp, 'DataField') or
       not IsPublishedProp(AComp, 'DataSource') then Exit;
    BoundField  := GetStrProp(AComp, 'DataField');
    BoundSource := GetObjectProp(AComp, 'DataSource');
    if (BoundField = '') or (BoundSource = nil) then
      Result := (ALevel <> mlOwned) and
        ((BoundField = '') or SameText(BoundField, AMapping.FieldName)) and
        HasGeneratedName(AComp, AMapping, cmDataAware, ALevel)
    else
      Result := (ALevel = mlOwned) and SameText(BoundField, AMapping.FieldName) and
        (BoundSource is TDataSource) and
        (TDataSource(BoundSource).DataSet <> nil) and
        SameText(TFEQueryInspector.ComponentPath(ARoot,
          TDataSource(BoundSource).DataSet), AQConf.QueryComponentName);
  end;

var
  Level: TMatchLevel;
  QI, FI, CI: Integer;
  QConf: TFEQueryConfig;
  C: TComponent;
begin
  if ARoot = nil then Exit;
  Claimed := TFPList.Create;
  try
    for Level := Low(TMatchLevel) to High(TMatchLevel) do
      for QI := 0 to AModel.QueryCount - 1 do
      begin
        QConf := AModel.GetQuery(QI);
        for FI := 0 to High(QConf.Fields) do
        begin
          if Level = Low(TMatchLevel) then
          begin
            QConf.Fields[FI].ExistingComponentName := '';
            QConf.Fields[FI].Rebinds := False;
          end
          else if QConf.Fields[FI].ExistingComponentName <> '' then
            Continue;
          for CI := 0 to ARoot.ComponentCount - 1 do
          begin
            C := ARoot.Components[CI];
            { Persistent TFields are named <Query><Field>; only controls count.
              Each control stands for one field at most. }
            if not (C is TControl) or (Claimed.IndexOf(C) >= 0) then Continue;
            if Matches(C, QConf, QConf.Fields[FI], Level) then
            begin
              QConf.Fields[FI].ExistingComponentName := C.Name;
              QConf.Fields[FI].Rebinds := (AModel.Mode = cmDataAware) and
                (Level <> mlOwned);
              Claimed.Add(C);
              Break;
            end;
          end;
        end;
        AModel.SetQuery(QI, QConf);
      end;
  finally
    Claimed.Free;
  end;
end;

end.
