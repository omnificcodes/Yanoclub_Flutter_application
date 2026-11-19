import '../../core/utils/format.dart';
import 'shop.dart';

/// One line of the shop's activity trail: who did what, when, from where,
/// and what changed. Mirrors `GET /api/mobile/merchant/activity`.
class AuditEvent {
  const AuditEvent({
    required this.id,
    this.at,
    required this.action,
    this.group,
    required this.groupLabel,
    required this.title,
    this.actorId,
    required this.actorName,
    this.actorType,
    this.source,
    this.sourceLabel,
    this.customerId,
    this.customerName,
    this.entityType,
    this.entityId,
    this.changes = const [],
    this.ip,
    this.meta,
  });

  final int id;
  final DateTime? at;

  /// Dotted key, e.g. `sale.updated`, `login.succeeded`.
  final String action;

  /// `sales | customers | rewards | orders | catalog | settings | team | security`.
  final String? group;
  final String groupLabel;
  final String title;
  final int? actorId;
  final String actorName;

  /// `owner | staff | customer | admin | integration | system`.
  final String? actorType;

  /// `web | app | api | pos | webhook | system`.
  final String? source;
  final String? sourceLabel;
  final int? customerId;
  final String? customerName;
  final String? entityType;
  final int? entityId;
  final List<AuditChange> changes;
  final String? ip;
  final Map<String, dynamic>? meta;

  /// The verb at the end of the action key: created, updated, deleted, succeeded…
  String get verb => action.contains('.') ? action.split('.').last : action;

  factory AuditEvent.fromJson(Map<String, dynamic> j) {
    final actor = mapOf(j['actor']);
    final customer = j['customer'] is Map ? mapOf(j['customer']) : null;
    final entity = j['entity'] is Map ? mapOf(j['entity']) : null;
    return AuditEvent(
      id: toInt(j['id']),
      at: Fmt.parseDate(j['at']),
      action: toStr(j['action']) ?? '',
      group: toStr(j['group']),
      groupLabel: toStr(j['group_label']) ?? 'Other',
      title: toStr(j['title']) ?? toStr(j['action']) ?? '',
      actorId: actor['id'] == null ? null : toInt(actor['id']),
      actorName: toStr(actor['name']) ?? 'System',
      actorType: toStr(actor['type']),
      source: toStr(j['source']),
      sourceLabel: toStr(j['source_label']),
      customerId: customer == null ? null : toInt(customer['id']),
      customerName: customer == null ? null : toStr(customer['name']),
      entityType: entity == null ? null : toStr(entity['type']),
      entityId: entity == null ? null : toInt(entity['id']),
      changes: listOfMaps(j['changes']).map(AuditChange.fromJson).toList(),
      ip: toStr(j['ip']),
      meta: j['meta'] is Map ? mapOf(j['meta']) : null,
    );
  }
}

/// A field that changed: "Amount: 300 → 350".
class AuditChange {
  const AuditChange({required this.field, required this.label, required this.from, required this.to});
  final String field;
  final String label;
  final String from;
  final String to;

  factory AuditChange.fromJson(Map<String, dynamic> j) => AuditChange(
        field: toStr(j['field']) ?? '',
        label: toStr(j['label']) ?? toStr(j['field']) ?? '',
        from: toStr(j['from']) ?? '—',
        to: toStr(j['to']) ?? '—',
      );
}

class ActivityGroup {
  const ActivityGroup({required this.key, required this.label, required this.count});
  final String key;
  final String label;
  final int count;

  factory ActivityGroup.fromJson(Map<String, dynamic> j) => ActivityGroup(key: toStr(j['key']) ?? '', label: toStr(j['label']) ?? '', count: toInt(j['count']));
}

/// Someone who appears in the trail, for the "who" filter.
class ActivityActor {
  const ActivityActor({required this.id, required this.name, this.type, required this.count});
  final int id;
  final String name;
  final String? type;
  final int count;

  factory ActivityActor.fromJson(Map<String, dynamic> j) => ActivityActor(id: toInt(j['id']), name: toStr(j['name']) ?? 'User', type: toStr(j['type']), count: toInt(j['count']));
}

class ActivityPage extends Paged<AuditEvent> {
  const ActivityPage({required super.items, required super.page, required super.lastPage, required super.total, this.groups = const [], this.actors = const [], this.ready = true});

  final List<ActivityGroup> groups;
  final List<ActivityActor> actors;

  /// False while the server is still being set up for the trail (migration pending).
  final bool ready;

  factory ActivityPage.fromJson(Map<String, dynamic> r) {
    final meta = mapOf(r['meta']);
    return ActivityPage(
      items: listOfMaps(r['data']).map(AuditEvent.fromJson).toList(),
      page: toInt(meta['current_page'], 1),
      lastPage: toInt(meta['last_page'], 1),
      total: toInt(meta['total']),
      groups: listOfMaps(meta['groups']).map(ActivityGroup.fromJson).toList(),
      actors: listOfMaps(meta['actors']).map(ActivityActor.fromJson).toList(),
      ready: meta['ready'] == null ? true : toBool(meta['ready']),
    );
  }
}
