unit FE_QueryInspector;

{$mode objfpc}{$H+}

interface

uses
  Classes, DB, FE_Types;

type
  { Reads TSQLQuery (and any TDataSet descendant) components from a TComponent
    root, typically the LookupRoot of the active form designer, and from the
    data modules open in the IDE.

    A component is identified by its path as seen from the form: "SQLQuery1"
    on the form itself, "DataModule1.SQLQuery1" elsewhere. }
  TFEQueryInspector = class
  public
    { Returns the paths, where Objects[i] = TDataSet instance.
      Caller owns the returned list. ADataModules may be nil. }
    class function FindDatasets(ARoot: TComponent;
      ADataModules: TFPList = nil): TStringList;

    class function ComponentPath(ARoot, AComp: TComponent): string;
    { The component with that path, or nil. }
    class function FindByPath(ARoot: TComponent; ADataModules: TFPList;
      const APath: string): TComponent;

    { Reads FieldDefs from ADataset and returns a TFEFieldMappings array.
      Calls FieldDefs.Update if the dataset is not active. }
    class function ReadFieldMappings(ADataset: TDataSet;
      AMode: TFEComponentMode): TFEFieldMappings;

    { How many field names both have. }
    class function CommonFields(const A, B: TFEFieldMappings): Integer;
    { Forgets lists whose dataset is not on this form; an imported configuration
      or a preset may name one. }
    class procedure DropMissingLookups(ARoot: TComponent; ADataModules: TFPList;
      var AFields: TFEFieldMappings);
    { ANew, as just read from the dataset, with the settings and the order of
      AOld. What the user did not change follows the dataset. }
    class function MergeFields(const ANew,
      AOld: TFEFieldMappings): TFEFieldMappings;

    { Returns the path of the TDataSource linked to ADataset, in ARoot or else
      next to the dataset, or an empty string if none is found. }
    class function FindDataSourceName(ARoot: TComponent;
      ADataset: TDataSet): string;
  end;

implementation

uses
  SysUtils, Math, FE_FieldMapper;

class function TFEQueryInspector.FindDatasets(ARoot: TComponent;
  ADataModules: TFPList): TStringList;

  procedure AddFrom(AOwner: TComponent);
  var
    I: Integer;
  begin
    for I := 0 to AOwner.ComponentCount - 1 do
      if AOwner.Components[I] is TDataSet then
        Result.AddObject(ComponentPath(ARoot, AOwner.Components[I]),
          AOwner.Components[I]);
  end;

var
  M: Integer;
begin
  Result := TStringList.Create;
  if ARoot = nil then Exit;
  AddFrom(ARoot);
  if ADataModules <> nil then
    for M := 0 to ADataModules.Count - 1 do
      AddFrom(TComponent(ADataModules[M]));
end;

class function TFEQueryInspector.ComponentPath(ARoot, AComp: TComponent): string;
begin
  Result := AComp.Name;
  if (AComp.Owner <> nil) and (AComp.Owner <> ARoot) then
    Result := AComp.Owner.Name + '.' + Result;
end;

class function TFEQueryInspector.FindByPath(ARoot: TComponent;
  ADataModules: TFPList; const APath: string): TComponent;
var
  P, M: Integer;
  Module: TComponent;
begin
  P := Pos('.', APath);
  if P = 0 then Exit(ARoot.FindComponent(APath));
  Result := nil;
  if ADataModules = nil then Exit;
  for M := 0 to ADataModules.Count - 1 do
  begin
    Module := TComponent(ADataModules[M]);
    if SameText(Module.Name, Copy(APath, 1, P - 1)) then
      Exit(Module.FindComponent(Copy(APath, P + 1, MaxInt)));
  end;
end;

class function TFEQueryInspector.ReadFieldMappings(ADataset: TDataSet;
  AMode: TFEComponentMode): TFEFieldMappings;
var
  I: Integer;
  Suggested: string;

  procedure FillFromField(AIdx: Integer; const AName: string;
    AKind: TFEFieldKind; AType: TFieldType; ARequired: Boolean; ASize: Integer);
  begin
    Suggested := TFEFieldMapper.KindToComponentClass(AKind, AMode);
    Result[AIdx].FieldName             := AName;
    Result[AIdx].FieldKind             := AKind;
    Result[AIdx].SuggestedClass        := Suggested;
    Result[AIdx].ComponentClass        := Suggested;
    Result[AIdx].UserOverridden        := False;
    Result[AIdx].Excluded              := False;
    Result[AIdx].LabelCaption          := TFEFieldMapper.SuggestCaption(AName);
    Result[AIdx].Hint                  := '';
    Result[AIdx].TabName               := '';
    Result[AIdx].GroupName             := '';
    Result[AIdx].ColumnIndex           := 0;
    Result[AIdx].Width                 := FE_CTRL_W;
    Result[AIdx].Height                := FE_CTRL_H;
    Result[AIdx].ExistingComponentName := '';
    Result[AIdx].GeneratedName         := '';
    Result[AIdx].Rebinds               := False;
    Result[AIdx].AreaIndex             := 0;
    { The database fills auto-increment values, so never demand them. }
    Result[AIdx].ValidationRule.Required  := ARequired and (AKind <> fkAutoInc);
    Result[AIdx].ValidationRule.HasMin    := False;
    Result[AIdx].ValidationRule.HasMax    := False;
    Result[AIdx].ValidationRule.MinValue  := 0;
    Result[AIdx].ValidationRule.MaxValue  := 0;
    Result[AIdx].ValidationRule.MinLength := 0;
    { Size only means "characters" for text; it is the scale of BCD fields. }
    if AKind = fkString then
      Result[AIdx].ValidationRule.MaxLength := ASize
    else
      Result[AIdx].ValidationRule.MaxLength := 0;

    { The database fills it. }
    Result[AIdx].ReadOnly := AKind = fkAutoInc;
    with Result[AIdx].Source do
    begin
      Known     := True;
      Origin    := foData;
      Hidden    := False;
      ReadOnly  := Result[AIdx].ReadOnly;
      Caption   := Result[AIdx].LabelCaption;
      Required  := Result[AIdx].ValidationRule.Required;
      MaxLength := Result[AIdx].ValidationRule.MaxLength;
      case AType of
        ftBCD, ftFMTBcd: Decimals := ASize;
        ftCurrency:      Decimals := 2;
      else
        Decimals := -1;
      end;
    end;
  end;

  { "#,##0.000" -> 3; -1 without a decimal separator. }
  function DecimalsOfFormat(const AFormat: string): Integer;
  var
    P: Integer;
  begin
    P := Pos('.', AFormat);
    if P = 0 then Exit(-1);
    Result := 0;
    while (P + Result < Length(AFormat)) and
          (AFormat[P + Result + 1] in ['0', '#']) do
      Inc(Result);
  end;

  { What only a persistent field knows. }
  procedure AddFieldProperties(AField: TField; var AMapping: TFEFieldMapping);
  begin
    { Without a label of its own a field returns its name. }
    if AField.DisplayLabel <> AField.FieldName then
      AMapping.LabelCaption := AField.DisplayLabel;
    case AField.FieldKind of
      DB.fkCalculated, DB.fkInternalCalc: AMapping.Source.Origin := foCalculated;
      DB.fkLookup:                        AMapping.Source.Origin := foLookup;
    end;
    if AMapping.Source.Origin <> foData then
      AMapping.ValidationRule.Required := False;
    AMapping.ReadOnly := AMapping.ReadOnly or AField.ReadOnly or
      (AMapping.Source.Origin = foCalculated) or
      { Only a TDBLookupComboBox can change one, through its key field. }
      ((AMapping.Source.Origin = foLookup) and (AMode = cmStandard));
    { The type does not tell; how the user shows the value does. }
    if (AField is TFloatField) and (AMapping.Source.Decimals < 0) then
    begin
      if TFloatField(AField).Currency then
        AMapping.Source.Decimals := 2
      else
        AMapping.Source.Decimals := Max(
          DecimalsOfFormat(TFloatField(AField).EditFormat),
          DecimalsOfFormat(TFloatField(AField).DisplayFormat));
    end;
    AMapping.Excluded := not AField.Visible;

    AMapping.Source.Caption  := AMapping.LabelCaption;
    AMapping.Source.Hidden   := AMapping.Excluded;
    AMapping.Source.ReadOnly := AMapping.ReadOnly;
    AMapping.Source.Required := AMapping.ValidationRule.Required;
  end;

begin
  Result := nil;

  { Priority 1: persistent fields created via the FieldEditor (always
    available at design-time, even without an active connection). }
  if ADataset.Fields.Count > 0 then
  begin
    SetLength(Result, ADataset.Fields.Count);
    for I := 0 to ADataset.Fields.Count - 1 do
    begin
      FillFromField(I,
        ADataset.Fields[I].FieldName,
        TFEFieldMapper.FieldToKind(ADataset.Fields[I]),
        ADataset.Fields[I].DataType,
        ADataset.Fields[I].Required,
        ADataset.Fields[I].Size);
      AddFieldProperties(ADataset.Fields[I], Result[I]);
    end;
    Exit;
  end;

  { Priority 2: FieldDefs — populated when the dataset was prepared or
    when FieldDefs.Update is called with an active connection. }
  try
    if ADataset.FieldDefs.Count = 0 then
      ADataset.FieldDefs.Update;
  except
    Exit; // no connection available — return empty
  end;

  if ADataset.FieldDefs.Count = 0 then Exit;

  SetLength(Result, ADataset.FieldDefs.Count);
  for I := 0 to ADataset.FieldDefs.Count - 1 do
    FillFromField(I,
      ADataset.FieldDefs[I].Name,
      TFEFieldMapper.FieldDefToKind(ADataset.FieldDefs[I]),
      ADataset.FieldDefs[I].DataType,
      ADataset.FieldDefs[I].Required,
      ADataset.FieldDefs[I].Size);
end;

{ The settings of AOld on the field that is now ANew. }
function MergeField(const ANew, AOld: TFEFieldMapping): TFEFieldMapping;
begin
  Result := AOld;
  Result.FieldName := ANew.FieldName;
  Result.FieldKind := ANew.FieldKind;
  Result.Source    := ANew.Source;

  if AOld.Source.Known then
  begin
    if AOld.LabelCaption = AOld.Source.Caption then
      Result.LabelCaption := ANew.LabelCaption;
    if AOld.Excluded = AOld.Source.Hidden then
      Result.Excluded := ANew.Excluded;
    if AOld.ReadOnly = AOld.Source.ReadOnly then
      Result.ReadOnly := ANew.ReadOnly;
    if AOld.ValidationRule.Required = AOld.Source.Required then
      Result.ValidationRule.Required := ANew.ValidationRule.Required;
    if AOld.ValidationRule.MaxLength = AOld.Source.MaxLength then
      Result.ValidationRule.MaxLength := ANew.ValidationRule.MaxLength;
  end
  else
  begin
    Result.Excluded := ANew.Excluded;
    Result.ReadOnly := ANew.ReadOnly;
  end;

  if AOld.FieldKind <> ANew.FieldKind then
  begin
    { The component and the rules were for another type. }
    Result.SuggestedClass := ANew.SuggestedClass;
    Result.ComponentClass := ANew.ComponentClass;
    Result.UserOverridden := False;
    Result.AdoptedFrom    := '';
    Result.EventStubs     := nil;
    Result.HasDecimals    := False;
    Result.CheckValues    := '';
    { Limits of a number suit any other number. }
    if not ((AOld.FieldKind in FE_NUMBER_KINDS) and
            (ANew.FieldKind in FE_NUMBER_KINDS)) then
      Result.ValidationRule := ANew.ValidationRule;
  end;

  { More characters than the field holds are never right. }
  with Result.ValidationRule do
  begin
    if ANew.Source.MaxLength > 0 then
      MaxLength := Min(MaxLength, ANew.Source.MaxLength);
    if MaxLength > 0 then
      MinLength := Min(MinLength, MaxLength);
  end;
end;

class function TFEQueryInspector.CommonFields(const A,
  B: TFEFieldMappings): Integer;
var
  I, J: Integer;
begin
  Result := 0;
  for I := 0 to High(A) do
    for J := 0 to High(B) do
      if SameText(A[I].FieldName, B[J].FieldName) then
      begin
        Inc(Result);
        Break;
      end;
end;

class procedure TFEQueryInspector.DropMissingLookups(ARoot: TComponent;
  ADataModules: TFPList; var AFields: TFEFieldMappings);
var
  I: Integer;
begin
  for I := 0 to High(AFields) do
    with AFields[I] do
      if (LookupDataset <> '') and
         not (FindByPath(ARoot, ADataModules, LookupDataset) is TDataSet) then
      begin
        LookupDataset := '';
        LookupKey     := '';
        LookupDisplay := '';
      end;
end;

class function TFEQueryInspector.MergeFields(const ANew,
  AOld: TFEFieldMappings): TFEFieldMappings;

  function Find(const AFields: TFEFieldMappings; const AName: string): Integer;
  begin
    Result := High(AFields);
    while (Result >= 0) and not SameText(AFields[Result].FieldName, AName) do
      Dec(Result);
  end;

var
  I, N, P: Integer;
  Merged: TFEFieldMappings;
begin
  Merged := nil;
  SetLength(Merged, Length(ANew));
  N := 0;
  for I := 0 to High(AOld) do
  begin
    P := Find(ANew, AOld[I].FieldName);
    if (P < 0) or (N > High(Merged)) then Continue;
    Merged[N] := MergeField(ANew[P], AOld[I]);
    Inc(N);
  end;
  SetLength(Merged, N);
  { A new field goes after the one it follows in the dataset. }
  for I := 0 to High(ANew) do
  begin
    if Find(AOld, ANew[I].FieldName) >= 0 then Continue;
    if I = 0 then
      P := 0
    else
      P := Find(Merged, ANew[I - 1].FieldName) + 1;
    Insert(ANew[I], Merged, P);
  end;
  Result := Merged;
end;

class function TFEQueryInspector.FindDataSourceName(ARoot: TComponent;
  ADataset: TDataSet): string;

  function FindIn(AOwner: TComponent): string;
  var
    I: Integer;
  begin
    Result := '';
    if AOwner = nil then Exit;
    for I := 0 to AOwner.ComponentCount - 1 do
      if (AOwner.Components[I] is TDataSource) and
         (TDataSource(AOwner.Components[I]).DataSet = ADataset) then
        Exit(ComponentPath(ARoot, AOwner.Components[I]));
  end;

begin
  Result := FindIn(ARoot);
  if (Result = '') and (ADataset.Owner <> ARoot) then
    Result := FindIn(ADataset.Owner);
end;

end.
