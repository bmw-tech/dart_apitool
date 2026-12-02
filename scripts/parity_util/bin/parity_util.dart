import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:parity_util/parity_util.dart';

CommandRunner<int> buildCommandRunner() {
  return CommandRunner<int>(
    'parity_util',
    'Parity comparison CLI for validating dart_apitool across real-world packages.',
  )..addCommand(CompareCommand());
}

Future<void> main(List<String> arguments) async {
  final runner = buildCommandRunner();
  final exitCodeResult = await runner.run(arguments) ?? 0;
  exit(exitCodeResult);
}
