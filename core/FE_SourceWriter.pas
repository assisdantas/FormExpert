unit FE_SourceWriter;

{$mode objfpc}{$H+}

{ Wraps CodeToolBoss calls to modify the Pascal source of the active form unit.
  Only uses methods that exist on TCodeToolManager across Lazarus 2.x / 3.x. }

interface

uses
  Classes;

type
  TFESourceWriter = class
  public
    { Ensures AUnitName appears in the main uses section of AUnitFile. }
    procedure EnsureUnitInUses(const AUnitFile, AUnitName: string);

    { Adds "ACompName: ACompClass;" to the published section of AFormClass. }
    procedure AddPublishedVar(const AUnitFile, AFormClass,
      ACompName, ACompClass: string);

    { Inserts a bare method stub into the implementation section.
      Uses direct buffer search+insert — works across all Lazarus versions. }
    procedure AddMethodStub(const AUnitFile, AFormClass,
      AMethodName, AMethodSignature: string);

    { Saves the code buffer and signals the IDE to reload open editors. }
    procedure Apply(const AUnitFile: string);
  end;

implementation

uses
  SysUtils,
  CodeToolManager, CodeCache,
  LazIDEIntf;

{ ---- helpers ---- }

function LoadBuffer(const AUnitFile: string): TCodeBuffer;
begin
  Result := CodeToolBoss.LoadFile(AUnitFile, True, False);
end;

{ ---- TFESourceWriter ---- }

procedure TFESourceWriter.EnsureUnitInUses(const AUnitFile, AUnitName: string);
var
  Buf: TCodeBuffer;
begin
  Buf := LoadBuffer(AUnitFile);
  if Buf = nil then Exit;
  CodeToolBoss.AddUnitToMainUsesSection(Buf, AUnitName, '');
end;

procedure TFESourceWriter.AddPublishedVar(const AUnitFile, AFormClass,
  ACompName, ACompClass: string);
var
  Buf: TCodeBuffer;
begin
  Buf := LoadBuffer(AUnitFile);
  if Buf = nil then Exit;
  { TCodeToolManager.AddPublishedVariable exists in Lazarus 2.x and 3.x }
  CodeToolBoss.AddPublishedVariable(Buf, AFormClass, ACompName, ACompClass);
end;

procedure TFESourceWriter.AddMethodStub(const AUnitFile, AFormClass,
  AMethodName, AMethodSignature: string);
var
  Buf:       TCodeBuffer;
  Source:    string;
  ImplMark:  string;
  InsertPos: Integer;
  Stub:      string;
begin
  Buf := LoadBuffer(AUnitFile);
  if Buf = nil then Exit;

  Source := Buf.Source;

  { Avoid duplicates }
  if Pos(AMethodName, Source) > 0 then Exit;

  { Find "implementation" keyword to anchor the insert point }
  ImplMark  := LowerCase('implementation');
  InsertPos := Pos(ImplMark, LowerCase(Source));
  if InsertPos = 0 then Exit;

  { Move past "implementation" line }
  InsertPos := InsertPos + Length('implementation');
  while (InsertPos <= Length(Source)) and
        (Source[InsertPos] in [#10, #13]) do
    Inc(InsertPos);

  { Build stub }
  Stub := LineEnding +
    AMethodSignature + ';' + LineEnding +
    'begin' + LineEnding +
    '  { TODO: ' + AFormClass + '.' + AMethodName + ' }' + LineEnding +
    'end;' + LineEnding + LineEnding;

  Buf.Replace(InsertPos - 1, 0, Stub);
end;

procedure TFESourceWriter.Apply(const AUnitFile: string);
var
  Buf: TCodeBuffer;
begin
  Buf := CodeToolBoss.FindFile(AUnitFile);
  if Buf <> nil then
    Buf.Save;
  if LazarusIDE <> nil then
    LazarusIDE.DoOpenEditorFile(AUnitFile, -1, -1, []);
end;

end.
