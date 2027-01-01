import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/domain/backup.dart';
import 'package:peakit/domain/journal.dart';
import '../tool/diary_migration.dart' as migration;
import 'domain_test.dart' show fresh, session;

void main() {
  late Directory root, folder;
  late File input, output;
  late Journal journal;
  setUp(() {
    root = Directory.systemTemp.createTempSync('peakit-check-');
    folder = Directory('${root.path}/copy');
    input = File('${root.path}/in.zip');
    output = File('${root.path}/out.zip');
    journal = fresh()
      ..history.add(session(0, 60, reps: 5))
      ..lastClock = 10;
    input.writeAsBytesSync(backup(journal));
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('Повторный экспорт сохраняет все данные, часы могут идти вперёд', () {
    migration.prepare(input, folder);
    final j = restore(File('${folder.path}/original.zip').readAsBytesSync())
      ..lastClock = 30;
    output.writeAsBytesSync(backup(j));
    migration.verify(folder, output);
    final report = folder.listSync().whereType<File>().singleWhere(
      (f) => f.path.contains('verified-'),
    );
    final summary = jsonDecode(report.readAsStringSync())['summary'];
    expect(summary['workouts'], 1);
    expect(summary['sets'], 1);
    expect(summary['measurements'], 1);
    expect(summary['achievements'], isNotEmpty);
    expect(
      () => migration.prepare(output, folder),
      throwsA(isA<FileSystemException>()),
    );
    expect(
      File('${folder.path}/original.zip').readAsBytesSync(),
      input.readAsBytesSync(),
    );
  });

  test(
    'Исходник, откат часов и изменение нагрузки при тех же счётчиках отклоняются',
    () {
      migration.prepare(input, folder);
      expect(() => migration.verify(folder, input), throwsStateError);
      journal.lastClock = 9;
      output.writeAsBytesSync(backup(journal));
      expect(() => migration.verify(folder, output), throwsStateError);
      journal.lastClock = 20;
      journal.history[0].moves.first.sets[0] = Entry(g: 61000, reps: 5);
      output.writeAsBytesSync(backup(journal));
      expect(() => migration.verify(folder, output), throwsStateError);
      expect(folder.listSync().length, 2);
    },
  );
  test('Повреждение ZIP или подмена защищённой копии блокирует сверку', () {
    migration.prepare(input, folder);
    final bytes = input.readAsBytesSync();
    bytes[bytes.length ~/ 2] ^= 1;
    output.writeAsBytesSync(bytes);
    expect(() => migration.verify(folder, output), throwsA(anything));
    expect(
      () => migration.prepare(output, Directory('${root.path}/bad')),
      throwsA(anything),
    );
    File('${folder.path}/original.zip').writeAsBytesSync(backup(Journal()));
    expect(() => migration.verify(folder, input), throwsStateError);
  });
}
