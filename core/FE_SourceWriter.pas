unit FE_SourceWriter;

{$mode objfpc}{$H+}

{ Source changes the IDE does not do by itself. Published variables and the
  uses clause of the created components are handled by the IDE, triggered by
  GlobalDesignHook.PersistentAdded (see FE_ComponentGenerator). }

interface

uses
  Classes, CodeCache;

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
    { For a unit only the method bodies need: goes to the implementation, so
      that two forms or modules may use each other. }
    class procedure EnsureUnitInImplementation(ABuf: TCodeBuffer;
      const AUnitName: string);
    { Puts a comment into those methods of AFormClass that are empty. The IDE
      can be configured to delete empty methods when saving; a comment is
      enough to keep them. }
    class procedure FillEmptyMethods(ABuf: TCodeBuffer; const AFormClass: string;
      ANames: TStrings);
  end;

implementation

uses
  SysUtils, CodeToolManager, CodeCompletionTool, CodeTree, LinkScanner,
  SourceChanger;

const
  STUB_COMMENT = '// Escreva aqui o código do evento';

class procedure TFESourceWriter.EnsureUnitInUses(ABuf: TCodeBuffer;
  const AUnitName: string);
begin
  CodeToolBoss.AddUnitToMainUsesSectionIfNeeded(ABuf, AUnitName, '');
end;

class procedure TFESourceWriter.EnsureUnitInImplementation(ABuf: TCodeBuffer;
  const AUnitName: string);
var
  NamePos, InPos: Integer;
begin
  { Adding to one section removes the unit from the other. }
  if not CodeToolBoss.FindUnitInAllUsesSections(ABuf, AUnitName, NamePos, InPos) then
    CodeToolBoss.AddUnitToImplementationUsesSection(ABuf, AUnitName, '');
end;

class procedure TFESourceWriter.FillEmptyMethods(ABuf: TCodeBuffer;
  const AFormClass: string; ANames: TStrings);
var
  Tool: TCodeTool;
  Cache: TSourceChangeCache;
  Node: TCodeTreeNode;
  Name: string;
  P: Integer;
begin
  if (ANames.Count = 0) or
     not CodeToolBoss.InitClassCompletion(ABuf, AFormClass, Tool) then Exit;
  try
    Tool.BuildTree(lsrEnd);
    Cache := CodeToolBoss.SourceChangeCache;
    Cache.MainScanner := Tool.Scanner;
    Node := Tool.FindImplementationNode;
    if Node <> nil then Node := Node.FirstChild;
    while Node <> nil do
    begin
      if Node.Desc = ctnProcedure then
      begin
        Name := Tool.ExtractProcName(Node, []);
        P := Pos('.', Name);
        if SameText(Copy(Name, 1, P - 1), AFormClass) and
           (ANames.IndexOf(Copy(Name, P + 1, MaxInt)) >= 0) and
           Tool.ProcBodyIsEmpty(Node) then
        begin
          P := Tool.FindProcBody(Node).StartPos + Length('begin');
          Cache.Replace(gtNone, gtNone, P, P, LineEnding + '  ' + STUB_COMMENT);
        end;
      end;
      Node := Node.NextBrother;
    end;
    Cache.Apply;
  except
    { The methods still work without the comment. }
    on E: Exception do ;
  end;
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
