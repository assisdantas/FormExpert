{ This file was automatically created by Lazarus. Do not edit!
  This source is only used to compile and install the package.
 }

unit formexpert;

{$warn 5023 off : no warning about unused units}
interface

uses
  formexpert_register, FE_Types, FE_FieldMapper, FE_QueryInspector, 
  FE_ComponentGenerator, FE_TargetFinder, FE_SourceWriter, 
  FE_ValidationBuilder, FE_WizardModel, FE_LayoutEngine, FE_WizardMain, 
  FE_StepMode, FE_StepQuery, FE_StepFields, FE_StepLayout, FE_StepValidation, 
  FE_StepPreview, FE_StepConfirm, FE_JsonSerializer, FE_ReuseDetector, 
  FE_PreviewRenderer, FE_SuggestionRules, FE_FieldOptions, FE_RulesDialog, 
  FE_Presets, FE_PresetDialog, FE_FormDiff, LazarusPackageIntf;

implementation

procedure Register;
begin
  RegisterUnit('formexpert_register', @formexpert_register.Register);
end;

initialization
  RegisterPackage('formexpert', @Register);
end.
