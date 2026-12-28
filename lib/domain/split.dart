import 'dart:math';

import 'journal.dart';

// ELO 4.0, ELO_SPLIT_RULES §6. The saved exercise name, muscle and order
// in the atlas can change independently of this historical mapping.
enum _Muscle {
  chest('грудь'),
  back('спина'),
  traps('трапеции'),
  shoulders('плечи'),
  biceps('бицепс'),
  triceps('трицепс'),
  grip('предплечья и хват'),
  abs('пресс и косые мышцы живота'),
  lowerBack('поясница'),
  glutes('ягодицы'),
  abductors('отводящие мышцы бедра'),
  adductors('приводящие мышцы бедра'),
  quads('квадрицепсы'),
  hamstrings('задняя поверхность бедра'),
  calves('голени');

  const _Muscle(this.label);
  final String label;
}

final _byId = _index();
Iterable<String> get splitExerciseIds => _byId.keys;

Map<String, List<_Muscle>> _index() {
  final result = <String, List<_Muscle>>{};
  void add(String ids, _Muscle primary, [_Muscle? secondary]) {
    final groups = [primary, ?secondary];
    for (final id in ids.split(' ')) {
      assert(!result.containsKey(id), 'Duplicate split exercise: $id');
      result[id] = groups;
    }
  }

  add(
    'bench incline atlas003 dbpress dbincline atlas006 atlas007 '
    'atlas008 chest atlas010 pressup fly atlas013 pec cross atlas016',
    .chest,
  );
  add(
    'atlas017 atlas018 pull chin atlas021 latWide atlas023 atlas024 '
    'pullover atlas026 atlas027 barrow atlas029 dbrow atlas031 '
    'atlas032 atlas033 atlas034 atlas035 rowV atlas037 atlas038 '
    'atlas039 assisted lat row tbar',
    .back,
  );
  add('atlas040 shrug atlas042 atlas043 atlas044 atlas045', .traps);
  add(
    'ohp atlas047 atlas048 shoulder atlas050 atlas051 laterals '
    'atlas053 atlas054 atlas055 atlas056 atlas057 atlas058 reverse '
    'atlas060 atlas061 face atlas062 atlas063 atlas064 atlas065',
    .shoulders,
  );
  add(
    'curl atlas067 atlas068 atlas069 atlas070 atlas071 atlas072 '
    'atlas073 dbcurl atlas075 atlas076 atlas077 atlas078 hammer '
    'atlas080 atlas081 atlas082 atlas083 atlas084 atlas085 atlas086 '
    'scott atlas088 cablecurl atlas090 atlas091 atlas092 atlas093',
    .biceps,
  );
  add(
    'close atlas095 dip atlas097 atlas098 atlas099 rope atlas101 '
    'atlas102 atlas103 atlas104 atlas105 atlas106 atlas107 atlas108 '
    'french atlas110 atlas111 atlas112 atlas113 atlas114 dipassist '
    'overtri',
    .triceps,
  );
  add(
    'atlas115 atlas116 atlas117 atlas118 atlas119 atlas120 platePinch '
    'atlas122 farmer hang',
    .grip,
  );
  add(
    'plank side crunch atlas126 atlas127 atlas128 atlas129 atlas130 '
    'cablecrunch atlas132 atlas133 atlas134 atlas135 atlas136 atlas137 '
    'woodchop atlas139 atlas140 knees',
    .abs,
  );
  add('hyper atlas142 atlas143 atlas144', .lowerBack);
  add('bridge bridgeMachine atlas147 thrust kickback', .glutes);
  add('atlas148 abduct', .abductors);
  add('atlas150', .adductors);
  add(
    'squat atlas152 atlas153 hack dbSquat frontKettlebells legpress '
    'extend atlas159 dbLungeForward split atlas161 front goblet air '
    'lunge',
    .quads,
  );
  add(
    'rdl atlas163 atlas164 atlas165 deadlift sumo legcurl atlas168 '
    'atlas169 atlas170',
    .hamstrings,
  );
  add(
    'calf seatedcalf atlas173 atlas174 atlas175 atlas176 atlas177 '
    'atlas178',
    .calves,
  );
  add('clean kbClean', .hamstrings, .traps);
  add('pushPress kbJerk doubleJerk', .quads, .shoulders);
  add('kbSnatch doubleSnatch kbCleanJerk', .hamstrings, .shoulders);
  return result;
}

/// One diary date, after filtering sessions and resolving edits in sportReplay.
class SplitLoad {
  final _units = List<int>.filled(_Muscle.values.length, 0);
  int _unknown = 0, _sets = 0;

  int get sets => _sets;

  SplitLoad(Iterable<Session> sessions) {
    for (final session in sessions) {
      for (final move in session.moves) {
        final count = move.work.length;
        if (count == 0) continue;
        _sets += count;
        final groups = _byId[move.ex.id];
        if (groups == null) {
          _unknown += 2 * count;
        } else {
          for (final group in groups) {
            _units[group.index] += 2 * count ~/ groups.length;
          }
        }
      }
    }
  }

  SplitComparison compare(SplitLoad today) {
    final total = min(sets, today.sets) * 2;
    var common = 0;
    final groups = <String>[];
    for (final group in _Muscle.values) {
      final overlap = min(_units[group.index], today._units[group.index]);
      if (overlap == 0) continue;
      common += overlap;
      groups.add(group.label);
    }
    final possible = min(total, common + _unknown + today._unknown);
    return SplitComparison._(
      common,
      possible,
      total,
      List.unmodifiable(groups),
    );
  }
}

/// All counts are in half-sets. Unknown IDs can raise only the upper bound.
class SplitComparison {
  const SplitComparison._(this.common, this.possible, this.total, this.groups);

  final int common, possible, total;
  final List<String> groups;
}
