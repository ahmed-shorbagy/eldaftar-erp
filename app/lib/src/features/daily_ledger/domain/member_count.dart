import 'closing_book.dart';

/// Owner note A7 of 2026-12-07 («تشيك بوكس … أحمد يظهرله في الموبايل الجدول
/// ده»), answered by the developer on 2026-12-07: the owner, or a partner
/// holding «تقفيل اليومية», gives an employee the day's count. A count that
/// matches closes the day; one that does not goes to the owner for review.

/// The latest count task of an employee on the open day.
final class MemberCountTask {
  const MemberCountTask({
    required this.taskId,
    required this.state,
    required this.assignedAt,
    required this.expiresAt,
    this.submittedAt,
    this.observations,
  });

  final String taskId;

  /// `assigned`, `expired`, `for_review`, `revoked` or `closed`.
  final String state;
  final DateTime assignedAt;
  final DateTime expiresAt;
  final DateTime? submittedAt;

  /// What he counted, `{stock, scrap}`; only for a count in review.
  final Map<String, Object?>? observations;

  bool get live => state == 'assigned';
  bool get forReview => state == 'for_review';
}

final class MemberCountEntry {
  const MemberCountEntry({
    required this.userId,
    required this.displayName,
    this.task,
  });

  final String userId;
  final String displayName;
  final MemberCountTask? task;
}

/// The employees of the shop on «تقفيل اليومية», each with today's task.
final class MemberCountBoard {
  const MemberCountBoard({
    required this.dayId,
    required this.serverNow,
    required this.members,
  });

  /// Null when the day is not open: no form can be given.
  final String? dayId;
  final DateTime serverNow;
  final List<MemberCountEntry> members;

  static const _states = {
    'assigned',
    'expired',
    'for_review',
    'revoked',
    'closed',
  };

  static MemberCountBoard parse(Object? value) {
    if (value is! Map ||
        value['ok'] != true ||
        value['members'] is! List ||
        (value['business_day_id'] != null &&
            value['business_day_id'] is! String)) {
      throw const FormatException('member_counts');
    }
    final members = <MemberCountEntry>[];
    for (final member in value['members'] as List) {
      if (member is! Map ||
          member['user_id'] is! String ||
          member['display_name'] is! String) {
        throw const FormatException('member_counts');
      }
      final task = member['task'];
      MemberCountTask? parsed;
      if (task != null) {
        if (task is! Map ||
            task['task_id'] is! String ||
            !_states.contains(task['state']) ||
            (task['observations'] != null && task['observations'] is! Map)) {
          throw const FormatException('member_counts');
        }
        parsed = MemberCountTask(
          taskId: task['task_id'] as String,
          state: task['state'] as String,
          assignedAt: _time(task['assigned_at']),
          expiresAt: _time(task['expires_at']),
          submittedAt: task['submitted_at'] == null
              ? null
              : _time(task['submitted_at']),
          observations: task['observations'] == null
              ? null
              : Map<String, Object?>.from(task['observations'] as Map),
        );
      }
      members.add(
        MemberCountEntry(
          userId: member['user_id'] as String,
          displayName: member['display_name'] as String,
          task: parsed,
        ),
      );
    }
    return MemberCountBoard(
      dayId: value['business_day_id'] as String?,
      serverNow: _time(value['server_now']),
      members: List.unmodifiable(members),
    );
  }
}

/// The form an employee was given. Names only: never a quantity.
final class MemberCountForm {
  const MemberCountForm({
    required this.taskId,
    required this.businessDate,
    required this.expiresAt,
    required this.serverNow,
    required this.itemStates,
    required this.knownItems,
    required this.pieces,
    required this.scrapKarats,
  });

  final String taskId;
  final String businessDate;
  final DateTime expiresAt;
  final DateTime serverNow;
  final Map<String, bool> itemStates;
  final List<String> knownItems;
  final List<ClosingPieceRow> pieces;
  final List<int> scrapKarats;

  /// Null when he has no form now.
  static MemberCountForm? parse(Object? value) {
    if (value is Map && value['state'] == 'none') return null;
    if (value is! Map ||
        value['state'] != 'assigned' ||
        value['task_id'] is! String ||
        value['business_date'] is! String ||
        value['item_states'] is! List ||
        value['known_items'] is! List ||
        value['pieces'] is! List ||
        value['scrap_karats'] is! List) {
      throw const FormatException('member_count_form');
    }
    final states = <String, bool>{};
    for (final entry in value['item_states'] as List) {
      if (entry is! Map ||
          entry['name'] is! String ||
          entry['active'] is! bool) {
        throw const FormatException('member_count_form');
      }
      states[entry['name'] as String] = entry['active'] as bool;
    }
    final pieces = <ClosingPieceRow>[];
    for (final piece in value['pieces'] as List) {
      if (piece is! Map ||
          piece['item_name'] is! String ||
          !const {'bullion', 'coin'}.contains(piece['category']) ||
          piece['karat'] is! int) {
        throw const FormatException('member_count_form');
      }
      pieces.add((
        itemName: piece['item_name'] as String,
        category: piece['category'] as String,
        karat: piece['karat'] as int,
      ));
    }
    return MemberCountForm(
      taskId: value['task_id'] as String,
      businessDate: value['business_date'] as String,
      expiresAt: _time(value['expires_at']),
      serverNow: _time(value['server_now']),
      itemStates: Map.unmodifiable(states),
      knownItems: List.unmodifiable(
        (value['known_items'] as List).whereType<String>(),
      ),
      pieces: List.unmodifiable(pieces),
      scrapKarats: List.unmodifiable(
        (value['scrap_karats'] as List).whereType<int>(),
      ),
    );
  }
}

DateTime _time(Object? value) {
  if (value is! String) throw const FormatException('member_counts');
  final parsed = DateTime.tryParse(value);
  if (parsed == null) throw const FormatException('member_counts');
  return parsed.toUtc();
}
