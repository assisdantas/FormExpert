unit formexpert_register;

{$mode objfpc}{$H+}

interface

{ Called by Lazarus when the package is installed/loaded. }
procedure Register;

implementation

uses
  Classes,
  MenuIntf, IDECommands, LazIDEIntf,
  FE_WizardMain;

procedure OnFormExpertClick(Sender: TObject);
begin
  TFEWizardMain.RunWizard;
end;

procedure Register;
var
  Cmd:    TIDECommand;
  CmdCat: TIDECommandCategory;
begin
  CmdCat := IDECommandList.FindCategoryByName('ToolsMenu');
  if CmdCat = nil then
    CmdCat := IDECommandList.CreateCategory(nil, 'ToolsMenu', 'Tools Menu', nil);

  Cmd := RegisterIDECommand(
    CmdCat,
    'FormExpert',
    'FormExpert — Gerar campos do SQLQuery',
    CleanIDEShortCut,
    CleanIDEShortCut,
    nil,
    @OnFormExpertClick);

  RegisterIDEMenuCommand(
    itmSecondaryTools,
    'mnuFormExpert',
    'FormExpert...',
    nil,
    nil,
    Cmd);
end;

end.
