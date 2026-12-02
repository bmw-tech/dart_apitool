import 'dart:io';

import 'package:dart_apitool/api_tool.dart';
import 'package:pubspec_parse/pubspec_parse.dart';
import 'package:test/test.dart';

void main() {
  group('version_utils', () {
    test('getOwnVersion matches pubspec.yaml version', () async {
      final pubspecContent = await File('pubspec.yaml').readAsString();
      final pubspec = Pubspec.parse(pubspecContent);
      final expectedVersion = pubspec.version?.canonicalizedVersion;

      expect(expectedVersion, isNotNull);
      expect(await getOwnVersion(), equals(expectedVersion));
    });
  });
}
