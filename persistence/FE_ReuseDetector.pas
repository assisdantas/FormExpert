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

    Data-aware mode: a control bound to the same dataset and field. A control
    with the generated name but no binding also counts.
    Standard mode: a control with the generated name (see ControlName). }
  TFEReuseDetector = class
  public
    { Name FormExpert gives to the control of a field: DBEditNOME. }
    class function ControlName(const AClassName, AFieldName: string): string;
    class procedure Detect(ARoot: TComponent; AModel: TFEWizardModel);
  end;

implementation

uses
  SysUtils, TypInfo, Controls, DB, FE_Types, FE_FieldMapper,
  FE_QueryInspector;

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

{ True for ABase itself and for ABase_2, ABase_3..., the names given when the
  same field exists in more than one dataset. }
function IsNameOrNumbered(const AName, ABase: string): Boolean;
var
  N: Integer;
begin
  Result := SameText(AName, ABase) or
    (SameText(Copy(AName, 1, Length(ABase) + 1), ABase + '_') and
     TryStrToInt(Copy(AName, Length(ABase) + 2, MaxInt), N));
end;

function HasGeneratedName(AComp: TComponent; const AMapping: TFEFieldMapping;
  AMode: TFEComponentMode): Boolean;
var
  Alternatives: TStringList;
  I: Integer;
begin
  Result := IsNameOrNumbered(AComp.Name, TFEReuseDetector.ControlName(
    AMapping.ComponentClass, AMapping.FieldName));
  if Result then Exit;
  Alternatives := TStringList.Create;
  try
    TFEFieldMapper.KindToAlternatives(AMapping.FieldKind, AMode, Alternatives);
    for I := 0 to Alternatives.Count - 1 do
      if IsNameOrNumbered(AComp.Name, TFEReuseDetector.ControlName(
           Alternatives[I], AMapping.FieldName)) then
        Exit(True);
  finally
    Alternatives.Free;
  end;
end;

class procedure TFEReuseDetector.Detect(ARoot: TComponent;
  AModel: TFEWizardModel);
var
  Claimed: TFPList;

  function Matches(AComp: TComponent; const AQConf: TFEQueryConfig;
    const AMapping: TFEFieldMapping): Boolean;
  var
    BoundField: string;
    BoundSource: TObject;
  begin
    if AModel.Mode = cmStandard then
      Exit(HasGeneratedName(AComp, AMapping, cmStandard));

    Result := False;
    if not IsPublishedProp(AComp, 'DataField') or
       not IsPublishedProp(AComp, 'DataSource') then Exit;
    BoundField  := GetStrProp(AComp, 'DataField');
    BoundSource := GetObjectProp(AComp, 'DataSource');
    if (BoundField = '') or (BoundSource = nil) then
      Result := ((BoundField = '') or SameText(BoundField, AMapping.FieldName))
        and HasGeneratedName(AComp, AMapping, cmDataAware)
    else
      Result := SameText(BoundField, AMapping.FieldName) and
        (BoundSource is TDataSource) and
        (TDataSource(BoundSource).DataSet <> nil) and
        SameText(TFEQueryInspector.ComponentPath(ARoot,
          TDataSource(BoundSource).DataSet), AQConf.QueryComponentName);
  end;

var
  QI, FI, CI: Integer;
  QConf: TFEQueryConfig;
  C: TComponent;
begin
  if ARoot = nil then Exit;
  Claimed := TFPList.Create;
  try
    for QI := 0 to AModel.QueryCount - 1 do
    begin
      QConf := AModel.GetQuery(QI);
      for FI := 0 to High(QConf.Fields) do
      begin
        QConf.Fields[FI].ExistingComponentName := '';
        for CI := 0 to ARoot.ComponentCount - 1 do
        begin
          C := ARoot.Components[CI];
          { Persistent TFields are named <Query><Field>; only controls count.
            Each control stands for one field at most. }
          if not (C is TControl) or (Claimed.IndexOf(C) >= 0) then Continue;
          if Matches(C, QConf, QConf.Fields[FI]) then
          begin
            QConf.Fields[FI].ExistingComponentName := C.Name;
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
