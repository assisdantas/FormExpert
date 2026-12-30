unit FE_FieldMapper;

{$mode objfpc}{$H+}

interface

uses
  DB, Classes, FE_Types;

type
  TFEFieldMapper = class
  public
    { Use AField.DataType — avoids dependency on specific TField subclasses
      that may not exist in all FPC/SQLDB versions. }
    class function DataTypeToKind(AType: TFieldType): TFEFieldKind;
    class function FieldToKind(AField: TField): TFEFieldKind;
    class function FieldDefToKind(AFieldDef: TFieldDef): TFEFieldKind;
    class function KindToComponentClass(Kind: TFEFieldKind;
      Mode: TFEComponentMode): string;

    { Fills AList with the component class alternatives for the given kind/mode.
      The first item is the default (same as KindToComponentClass). }
    class procedure KindToAlternatives(Kind: TFEFieldKind;
      Mode: TFEComponentMode; AList: TStrings);

    { The suggestion for a field without a rule of the user. }
    class function DefaultClass(const AMapping: TFEFieldMapping;
      Mode: TFEComponentMode): string;
    { Decimal places of the component; AKnown = False means a guess. }
    class function DecimalsOf(const AMapping: TFEFieldMapping;
      out AKnown: Boolean): Integer;
    { "S;N": the values of a check box or radio group, checked one first. }
    class function CheckValuesOf(const AMapping: TFEFieldMapping): string;

    { Name of the kind in files. }
    class function KindId(Kind: TFEFieldKind): string;
    class function KindOfId(const AId: string): TFEFieldKind;

    { Portuguese display name of the kind. }
    class function KindCaption(Kind: TFEFieldKind): string;

    { Returns AClassName if it is usable in Mode, otherwise its counterpart
      in that mode (or the default suggestion when there is none). }
    class function AdaptClassToMode(const AClassName: string;
      Kind: TFEFieldKind; Mode: TFEComponentMode): string;

    class function ComponentUnitName(const AClassName: string): string;
    class function SuggestCaption(const AFieldName: string): string;
  end;

implementation

uses
  SysUtils, StrUtils;

class function TFEFieldMapper.DataTypeToKind(AType: TFieldType): TFEFieldKind;
begin
  case AType of
    ftAutoInc:                           Result := fkAutoInc;
    ftBoolean:                           Result := fkBoolean;
    ftMemo, ftWideMemo, ftFmtMemo,
    ftOraClob:                           Result := fkMemo;
    ftBlob, ftGraphic, ftTypedBinary,
    ftOraBlob:                           Result := fkBlob;
    ftDate:                              Result := fkDate;
    ftTime:                              Result := fkTime;
    ftDateTime, ftTimeStamp:             Result := fkDateTime;
    ftString, ftFixedChar, ftWideString,
    ftFixedWideChar, ftGuid:             Result := fkString;
    ftSmallint, ftInteger, ftWord:       Result := fkInteger;
    ftLargeint:                          Result := fkLargeInt;
    ftFloat, ftCurrency, ftBCD,
    ftFMTBcd:                            Result := fkFloat;
  else
    Result := fkUnknown;
  end;
end;

class function TFEFieldMapper.FieldToKind(AField: TField): TFEFieldKind;
begin
  Result := DataTypeToKind(AField.DataType);
end;

class function TFEFieldMapper.FieldDefToKind(AFieldDef: TFieldDef): TFEFieldKind;
begin
  Result := DataTypeToKind(AFieldDef.DataType);
end;

class function TFEFieldMapper.KindCaption(Kind: TFEFieldKind): string;
const
  Names: array[TFEFieldKind] of string = (
    'Texto', 'Inteiro', 'Inteiro 64 bits', 'Decimal', 'Lógico', 'Data', 'Hora', 'Data/hora',
    'Memo', 'Blob', 'Autoincremento', 'Desconhecido');
begin
  Result := Names[Kind];
end;

class function TFEFieldMapper.KindId(Kind: TFEFieldKind): string;
const
  Ids: array[TFEFieldKind] of string = (
    'string', 'integer', 'largeint', 'float', 'boolean', 'date', 'time',
    'datetime', 'memo', 'blob', 'autoinc', 'unknown');
begin
  Result := Ids[Kind];
end;

class function TFEFieldMapper.KindOfId(const AId: string): TFEFieldKind;
begin
  for Result := Low(TFEFieldKind) to High(TFEFieldKind) do
    if KindId(Result) = AId then Exit;
  Result := fkUnknown;
end;

class function TFEFieldMapper.DefaultClass(const AMapping: TFEFieldMapping;
  Mode: TFEComponentMode): string;
begin
  if (Mode = cmDataAware) and (AMapping.Source.Origin = foLookup) then
    Result := 'TDBLookupComboBox'
  else
    Result := KindToComponentClass(AMapping.FieldKind, Mode);
end;

class function TFEFieldMapper.DecimalsOf(const AMapping: TFEFieldMapping;
  out AKnown: Boolean): Integer;
begin
  AKnown := True;
  if AMapping.HasDecimals then Exit(AMapping.Decimals);
  if AMapping.Source.Known and (AMapping.Source.Decimals >= 0) then
    Exit(AMapping.Source.Decimals);
  AKnown := False;
  Result := 2;   // the default of TFloatSpinEdit
end;

class function TFEFieldMapper.CheckValuesOf(const AMapping: TFEFieldMapping): string;
begin
  Result := AMapping.CheckValues;
  if Result = '' then Result := AMapping.SuggestedValues;
  if Result = '' then
    case AMapping.FieldKind of
      fkBoolean:             Result := 'True;False';
      fkInteger, fkLargeInt,
      fkFloat:               Result := '1;0';
    else
      Result := 'S;N';
    end;
end;

class function TFEFieldMapper.AdaptClassToMode(const AClassName: string;
  Kind: TFEFieldKind; Mode: TFEComponentMode): string;
var
  Alternatives: TStringList;
  Other: string;
begin
  Result := AClassName;
  Alternatives := TStringList.Create;
  try
    KindToAlternatives(Kind, Mode, Alternatives);
    if Alternatives.IndexOf(AClassName) >= 0 then Exit;

    { Not an alternative of this mode. If it belongs to the other mode, use its
      counterpart (TDBMemo <-> TMemo); a third-party class is left untouched. }
    if Mode = cmDataAware then
      KindToAlternatives(Kind, cmStandard, Alternatives)
    else
      KindToAlternatives(Kind, cmDataAware, Alternatives);
    if (AClassName <> '') and (Alternatives.IndexOf(AClassName) < 0) then Exit;

    if Mode = cmDataAware then
      Other := 'TDB' + Copy(AClassName, 2, MaxInt)
    else
      Other := 'T' + Copy(AClassName, 4, MaxInt);
    KindToAlternatives(Kind, Mode, Alternatives);
    if Alternatives.IndexOf(Other) >= 0 then
      Result := Other
    else
      Result := KindToComponentClass(Kind, Mode);
  finally
    Alternatives.Free;
  end;
end;

class function TFEFieldMapper.KindToComponentClass(Kind: TFEFieldKind;
  Mode: TFEComponentMode): string;
begin
  if Mode = cmDataAware then
    case Kind of
      fkString:   Result := 'TDBEdit';
      fkInteger:  Result := 'TDBEdit';
      fkLargeInt: Result := 'TDBEdit';
      fkFloat:    Result := 'TDBEdit';
      fkBoolean:  Result := 'TDBCheckBox';
      fkDate:     Result := 'TDBDateTimePicker';
      fkTime:     Result := 'TDBDateTimePicker';
      fkDateTime: Result := 'TDBDateTimePicker';
      fkMemo:     Result := 'TDBMemo';
      fkBlob:     Result := 'TDBImage';
      fkAutoInc:  Result := 'TDBEdit';
    else
      Result := 'TDBEdit';
    end
  else
    case Kind of
      fkString:   Result := 'TEdit';
      fkInteger:  Result := 'TSpinEdit';
      { TSpinEdit has 32 bits only. }
      fkLargeInt: Result := 'TEdit';
      fkFloat:    Result := 'TFloatSpinEdit';
      fkBoolean:  Result := 'TCheckBox';
      fkDate:     Result := 'TDateTimePicker';
      fkTime:     Result := 'TDateTimePicker';
      fkDateTime: Result := 'TDateTimePicker';
      fkMemo:     Result := 'TMemo';
      fkBlob:     Result := 'TImage';
      fkAutoInc:  Result := 'TEdit';
    else
      Result := 'TEdit';
    end;
end;

class procedure TFEFieldMapper.KindToAlternatives(Kind: TFEFieldKind;
  Mode: TFEComponentMode; AList: TStrings);
begin
  AList.Clear;
  if Mode = cmDataAware then
    case Kind of
      fkString:
        begin
          AList.Add('TDBEdit');
          AList.Add('TDBMemo');
          AList.Add('TDBComboBox');
          AList.Add('TDBLookupComboBox');
          AList.Add('TDBCheckBox');
          AList.Add('TDBRadioGroup');
        end;
      fkInteger, fkLargeInt, fkFloat:
        begin
          AList.Add('TDBEdit');
          AList.Add('TDBText');
          AList.Add('TDBLookupComboBox');
          AList.Add('TDBCheckBox');
          AList.Add('TDBRadioGroup');
        end;
      fkBoolean:
        begin
          AList.Add('TDBCheckBox');
          AList.Add('TDBRadioGroup');
        end;
      fkDate, fkTime, fkDateTime:
        begin
          AList.Add('TDBDateTimePicker');
          AList.Add('TDBEdit');
        end;
      fkMemo:
        begin
          AList.Add('TDBMemo');
          AList.Add('TDBEdit');
        end;
      fkBlob:
        begin
          AList.Add('TDBImage');
          AList.Add('TDBMemo');
        end;
      fkAutoInc:
        begin
          AList.Add('TDBEdit');
          AList.Add('TDBText');
        end;
    else
      AList.Add('TDBEdit');
    end
  else
    case Kind of
      fkString:
        begin
          AList.Add('TEdit');
          AList.Add('TMemo');
          AList.Add('TComboBox');
          AList.Add('TCheckBox');
          AList.Add('TRadioGroup');
        end;
      fkInteger:
        begin
          AList.Add('TSpinEdit');
          AList.Add('TEdit');
          AList.Add('TCheckBox');
          AList.Add('TRadioGroup');
        end;
      fkLargeInt:
        AList.Add('TEdit');
      fkFloat:
        begin
          AList.Add('TFloatSpinEdit');
          AList.Add('TEdit');
          AList.Add('TCheckBox');
          AList.Add('TRadioGroup');
        end;
      fkBoolean:
        begin
          AList.Add('TCheckBox');
          AList.Add('TRadioGroup');
        end;
      fkDate, fkTime, fkDateTime:
        begin
          AList.Add('TDateTimePicker');
          AList.Add('TEdit');
        end;
      fkMemo:
        begin
          AList.Add('TMemo');
          AList.Add('TEdit');
        end;
      fkBlob:
        begin
          AList.Add('TImage');
          AList.Add('TMemo');
        end;
      fkAutoInc:
        AList.Add('TEdit');
    else
      AList.Add('TEdit');
    end;
end;

class function TFEFieldMapper.ComponentUnitName(const AClassName: string): string;
begin
  if AClassName = 'TDBDateTimePicker' then
    Result := 'DBDateTimePicker'
  else if Copy(AClassName, 1, 3) = 'TDB' then
    Result := 'DBCtrls'
  else if (AClassName = 'TSpinEdit') or (AClassName = 'TFloatSpinEdit') then
    Result := 'Spin'
  else if AClassName = 'TDateTimePicker' then
    Result := 'DateTimePicker'
  else if (AClassName = 'TImage') or (AClassName = 'TRadioGroup') then
    Result := 'ExtCtrls'
  else
    Result := 'StdCtrls';
end;

class function TFEFieldMapper.SuggestCaption(const AFieldName: string): string;
var
  S: string;
  I: Integer;
  AtWordStart: Boolean;
begin
  { Split underscores and camelCase humps into separate words. Guard the
    camelCase check to a lower/digit -> upper transition only — an all-caps
    DB field name (e.g. "VALOR_VENDA_BRUTO") has every char satisfy
    "is uppercase and previous isn't a space", which used to insert a space
    before every single letter. }
  S := StringReplace(AFieldName, '_', ' ', [rfReplaceAll]);
  Result := '';
  for I := 1 to Length(S) do
  begin
    if (I > 1) and (S[I] in ['A'..'Z']) and (S[I - 1] in ['a'..'z', '0'..'9']) then
      Result := Result + ' ';
    Result := Result + S[I];
  end;

  { Title-case each word so an all-caps field name reads as a normal
    caption instead of shouting. }
  S := LowerCase(Result);
  Result := '';
  AtWordStart := True;
  for I := 1 to Length(S) do
  begin
    if S[I] = ' ' then
    begin
      Result := Result + ' ';
      AtWordStart := True;
    end
    else
    begin
      if AtWordStart then
        Result := Result + UpCase(S[I])
      else
        Result := Result + S[I];
      AtWordStart := False;
    end;
  end;
end;

end.
