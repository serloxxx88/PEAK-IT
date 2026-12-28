import 'journal.dart';

// A selected template is not a link. Older journals also allowed a booking
// to fulfil the plan, while version 4 treats it as a free workout.
bool isPlanSession(Journal journal, Session session) =>
    session.plan != null &&
    (!journal.usesV4 || session.booking == null) &&
    journal.slot(session.day)?.plan.id == session.plan;

bool isPlanCompleted(Journal journal, Session session) =>
    session.end != null &&
    !journal.stopped(session.day) &&
    journal.passedForRating(session);

/// One date in both the calendar and its detail sheet. A booking is removed
/// by Journal.finish, so an existing booking always represents another visit.
class WorkoutDay {
  WorkoutDay(
    Journal journal,
    this.day, {
    required this.today,
    List<Session>? sessions,
  }) : slot = journal.slot(day),
       paused = journal.stopped(day),
       movedTo = journal.transfers[day],
       booking = journal.bookings[day],
       draft = journal.draft {
    saved = (sessions ?? journal.history.where((w) => w.day == day)).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    linked = saved.where((w) => w.plan != null).firstOrNull;
    planInProgress =
        hasPlan && draft?.day == day && isPlanSession(journal, draft!);
    planSession = saved.where((w) => isPlanSession(journal, w)).firstOrNull;
    planDone = planSession != null && isPlanCompleted(journal, planSession!);
  }

  final Day day, today;
  final Slot? slot;
  final bool paused;
  final Day? movedTo;
  final WorkoutSeed? booking;
  final Session? draft;
  late final Session? linked, planSession;
  late final List<Session> saved;
  late final freeSessions = saved.where((w) => w != planSession).toList();
  late final bool planDone, planInProgress;

  bool get hasPlan => slot != null && !paused;
  bool get freeDone => saved.length > (planSession == null ? 0 : 1);
  bool get hasFree => booking != null || freeDone;
  bool get canStartPlan =>
      hasPlan && day <= today && linked == null && draft == null;
  bool get needsChoice => canStartPlan && booking != null;
  String get startLabel => draft != null
      ? draft!.logged
            ? 'Продолжить запись'
            : 'Продолжить тренировку'
      : needsChoice
      ? 'Выбрать тренировку'
      : canStartPlan
      ? 'Начать по плану'
      : 'Начать тренировку';
  bool get bookingInProgress => draft?.booking == day;
  String get planStatus {
    if (paused) return 'Пауза';
    if (planDone) return 'План зачтён';
    if (planInProgress) return 'В процессе';
    if (planSession case final w?) {
      return slot!.count(w) == 0
          ? 'План не зачтён · 0 из ${slot!.requiredSets}'
          : 'Выполнено частично';
    }
    if (day < today) return 'Нет занятия по плану';
    if (linked != null) return 'План не зачтён';
    return 'Предстоит';
  }

  String get bookingStatus => bookingInProgress
      ? 'В процессе'
      : day < today
      ? 'Не начата'
      : 'Предстоит';
}
