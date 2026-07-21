unit FE_ReuseDetector;

{$mode objfpc}{$H+}

interface

uses
  Classes, FE_Types;

type
  { Scans a TComponent tree (typically the form's LookupRoot) looking for
    components whose names are derived from field names.  Fills the
    ExistingComponentName field of each TFEFieldMapping it recognises. }
  TFEReuseDetector = class
  public
    class procedure Detect(ARoot: TComponent;
      var AMappings: TFEFieldMappings);

  private
    { Returns the name of a component in ARoot that appears to represent
      AFieldName, or '' if none found. }
    class function FindExisting(ARoot: TComponent;
      const AFieldName: string): string;
  end;

implementation

uses
  SysUtils;

{ Component name prefixes that FormExpert itself generates, plus common
  prefixes used by Lazarus wizards and by-hand coding. }
const
  KnownPrefixes: array[0..9] of string = (
    'DBEdit', 'Edit', 'DBMemo', 'Memo', 'DBCheckBox', 'CheckBox',
    'DBDateTimePicker', 'DateTimePicker', 'DBImage', 'SpinEdit'
  );

class function TFEReuseDetector.FindExisting(ARoot: TComponent;
  const AFieldName: string): string;
var
  I, P: Integer;
  C: TComponent;
  Suffix: string;
begin
  Result := '';
  Suffix := LowerCase(AFieldName);
  for I := 0 to ARoot.ComponentCount - 1 do
  begin
    C := ARoot.Components[I];
    for P := 0 to High(KnownPrefixes) do
    begin
      if LowerCase(C.Name) = LowerCase(KnownPrefixes[P]) + Suffix then
      begin
        Result := C.Name;
        Exit;
      end;
    end;
    { Also match if the component name ends with the field name (case-insensitive) }
    if (Length(C.Name) > Length(AFieldName)) and
       (LowerCase(Copy(C.Name, Length(C.Name) - Length(AFieldName) + 1,
                       Length(AFieldName))) = Suffix) then
    begin
      Result := C.Name;
      Exit;
    end;
  end;
end;

class procedure TFEReuseDetector.Detect(ARoot: TComponent;
  var AMappings: TFEFieldMappings);
var
  I: Integer;
begin
  if ARoot = nil then Exit;
  for I := 0 to High(AMappings) do
    AMappings[I].ExistingComponentName :=
      FindExisting(ARoot, AMappings[I].FieldName);
end;

end.
