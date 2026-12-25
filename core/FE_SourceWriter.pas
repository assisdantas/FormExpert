unit FE_SourceWriter;

{$mode objfpc}{$H+}

{ Source changes the IDE does not do by itself. Published variables and the
  uses clause of the created components are handled by the IDE, triggered by
  GlobalDesignHook.PersistentAdded (see FE_ComponentGenerator). }

interface

uses
  CodeCache;

type
  TFEAddMethodResult = (amAdded, amAlreadyExists, amFailed);

  TFESourceWriter = class
  public
    { Declares AHeader (e.g. "function Validar: Boolean;") in the public
      section of AFormClass and inserts ABody, the whole method, into the
      implementation. An existing method of that name is never touched. }
    class function AddMethod(ABuf: TCodeBuffer; const AFormClass, AName,
      AHeader, ABody: string; out AError: string): TFEAddMethodResult;
    class procedure EnsureUnitInUses(ABuf: TCodeBuffer; const AUnitName: string);
  end;

implementation

uses
  SysUtils, CodeToolManager, CodeCompletionTool;

class procedure TFESourceWriter.EnsureUnitInUses(ABuf: TCodeBuffer;
  const AUnitName: string);
begin
  CodeToolBoss.AddUnitToMainUsesSectionIfNeeded(ABuf, AUnitName, '');
end;

class function TFESourceWriter.AddMethod(ABuf: TCodeBuffer; const AFormClass,
  AName, AHeader, ABody: string; out AError: string): TFEAddMethodResult;
var
  Tool: TCodeTool;
  CleanDef: string;
begin
  Result := amFailed;
  AError := '';
  if not CodeToolBoss.InitClassCompletion(ABuf, AFormClass, Tool) then
  begin
    AError := CodeToolBoss.ErrorMessage;
    Exit;
  end;
  { Unlike the methods of CodeToolBoss, those of the tool raise exceptions,
    e.g. for syntax errors in the unit. }
  try
    CleanDef := UpperCase(AName) + ';';
    if Tool.ProcExistsInCodeCompleteClass(CleanDef, False) then
      Exit(amAlreadyExists);
    Tool.AddClassInsertion(CleanDef, AHeader, AName, ncpPublicProcs, nil, ABody);
    if Tool.ApplyClassCompletion(True) then
      Result := amAdded;
  except
    on E: Exception do AError := E.Message;
  end;
end;

end.
