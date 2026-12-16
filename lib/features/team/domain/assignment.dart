import 'dart:convert';

import '../../../core/database/app_database.dart';

/// Where a team task stands (server/caregiver_relay/lib/src/orgs.dart):
///
/// ```text
///   assigned ──> in_progress ──> submitted ──> approved
///      │  ▲           ▲      (report)  │
///      │  └─ returned ┴────────────────┘  an admin sends it back
///      └──> declined (member)        cancelled (admin, at any point)
/// ```
///
/// Only approved tasks count as complete.
enum AssignmentStatus {
  assigned('assigned'),
  inProgress('in_progress'),
  submitted('submitted'),
  approved('approved'),
  returned('returned'),
  declined('declined'),
  cancelled('cancelled');

  const AssignmentStatus(this.wire);

  /// The name the server uses.
  final String wire;

  static AssignmentStatus parse(String wire) =>
      values.firstWhere((s) => s.wire == wire, orElse: () => assigned);

  /// The assignee is still working on it.
  bool get isOpen => this == assigned || this == inProgress || this == returned;

  /// Nothing more will happen to it (unless an admin reopens it).
  bool get isClosed => this == approved || this == declined || this == cancelled;
}

/// One step of an assignment's checklist.
class ChecklistItem {
  const ChecklistItem(this.id, this.text, this.done);
  final String id;
  final String text;
  final bool done;
}

/// A proof photo; the image stays on the server.
class PhotoRef {
  const PhotoRef(this.id, this.type);
  final String id;
  final String type;
}

extension AssignmentRowX on AssignmentRow {
  AssignmentStatus get state => AssignmentStatus.parse(status);

  /// The checklist, with ticks made on this phone but not yet sent.
  List<ChecklistItem> get checklistItems {
    final pending = pendingTicks == null
        ? const <String, Object?>{}
        : (jsonDecode(pendingTicks!) as Map).cast<String, Object?>();
    return [
      for (final i in (jsonDecode(checklist) as List).cast<Map>())
        ChecklistItem(
          i['id'] as String,
          i['text'] as String,
          (pending[i['id']] ?? i['done']) == true,
        ),
    ];
  }

  List<PhotoRef> get photoRefs => [
        for (final p in (jsonDecode(photos) as List).cast<Map>())
          PhotoRef(p['id'] as String, p['type'] as String? ?? 'image/jpeg'),
      ];

  /// Waiting to be sent to the server.
  bool get hasPendingChanges => pendingStatus != null || pendingTicks != null;
}

/// Owners and admins manage the team; members do their own tasks.
bool isAdminRole(String role) => role == 'owner' || role == 'admin';

extension TeamRowX on TeamRow {
  bool get isAdmin => isAdminRole(role);
  bool get isOwner => role == 'owner';
}

/// Notification payload that opens an assignment instead of a task.
const assignmentPayloadPrefix = 'assignment:';
