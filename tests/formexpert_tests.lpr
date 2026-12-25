program formexpert_tests;

{ Console tests of the parts that do not need a running IDE:
    lazbuild tests\formexpert_tests.lpi
    tests\lib\formexpert_tests.exe -a --format=plain }

{$mode objfpc}{$H+}

uses
  Interfaces, Classes, consoletestrunner, fe_testcases;

var
  App: TTestRunner;
begin
  App := TTestRunner.Create(nil);
  App.Initialize;
  App.Run;
  App.Free;
end.
