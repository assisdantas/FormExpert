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
    class function FieldToKind(AField: TField): TFEFieldKind;
    class function FieldDefToKind(AFieldDef: TFieldDef): TFEFieldKind;
    class function KindToComponentClass(Kind: TFEFieldKind;
      Mode: TFEComponentMode): string;

    { Fills AList with the component class alternatives for the given kind/mode.
      The first item is the default (same as KindToComponentClass). }
    class procedure KindToAlternatives(Kind: TFEFieldKind;
      Mode: TFEComponentMode; AList: TStrings);

    class function ComponentUnitName(const AClassName: string): string;
    class function SuggestCaption(const AFieldName: string): string;
  end;

implementation

uses
  SysUtils, StrUtils;

class function TFEFieldMapper.FieldToKind(AField: TField): TFEFieldKind;
begin
  case AField.DataType of
    ftAutoInc:                           Result := fkAutoInc;
    ftBoolean:                           Result := fkBoolean;
    ftMemo, ftWideMemo:                  Result := fkMemo;
    ftBlob, ftGraphic:                   Result := fkBlob;
    ftDate:                              Result := fkDate;
    ftTime:                              Result := fkTime;
    ftDateTime, ftTimeStamp:             Result := fkDateTime;
    ftString, ftFixedChar, ftWideString: Result := fkString;
    ftSmallint, ftInteger, ftWord,
    ftLargeint:                          Result := fkInteger;
    ftFloat, ftCurrency, ftBCD,
    ftFMTBcd:                            Result := fkFloat;
  else
    Result := fkUnknown;
  end;
end;

class function TFEFieldMapper.FieldDefToKind(AFieldDef: TFieldDef): TFEFieldKind;
begin
  case AFieldDef.DataType of
    ftAutoInc:                           Result := fkAutoInc;
    ftBoolean:                           Result := fkBoolean;
    ftMemo, ftWideMemo:                  Result := fkMemo;
    ftBlob, ftGraphic:                   Result := fkBlob;
    ftDate:                              Result := fkDate;
    ftTime:                              Result := fkTime;
    ftDateTime, ftTimeStamp:             Result := fkDateTime;
    ftString, ftFixedChar, ftWideString: Result := fkString;
    ftSmallint, ftInteger, ftWord,
    ftLargeint:                          Result := fkInteger;
    ftFloat, ftCurrency, ftBCD,
    ftFMTBcd:                            Result := fkFloat;
  else
    Result := fkUnknown;
  end;
end;

class function TFEFieldMapper.KindToComponentClass(Kind: TFEFieldKind;
  Mode: TFEComponentMode): string;
begin
  if Mode = cmDataAware then
    case Kind of
      fkString:   Result := 'TDBEdit';
      fkInteger:  Result := 'TDBEdit';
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
        end;
      fkInteger, fkFloat:
        begin
          AList.Add('TDBEdit');
          AList.Add('TDBText');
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
        end;
      fkInteger:
        begin
          AList.Add('TSpinEdit');
          AList.Add('TEdit');
        end;
      fkFloat:
        begin
          AList.Add('TFloatSpinEdit');
          AList.Add('TEdit');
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
  if Copy(AClassName, 1, 3) = 'TDB' then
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
