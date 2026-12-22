part of 'main.dart';

String _busPath(String id) {
  final slash = id.indexOf('/');
  return '${id.substring(0, slash)}/${Uri.encodeComponent(id.substring(slash + 1))}';
}

String _directoryLabel(Json row) => [
  row['name'],
  row['detail'],
].whereType<String>().where((value) => value.isNotEmpty).join(' · ');

class TransitDirectories {
  TransitDirectories(this.query, this.prefs);

  final Query query;
  final SharedPreferences? prefs;
  final _saved = <String, Json>{};
  final _pending = <String, Future<Json>>{};

  String _key(String system) => 'transit-directory-v1-$system';

  Json? cached(String system) {
    final inMemory = _saved[system];
    if (inMemory != null) return inMemory;
    final raw = prefs?.getString(_key(system));
    if (raw == null) return null;
    try {
      return _saved[system] = jsonDecode(raw) as Json;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Future<Json> load(String system, {required bool refresh}) async {
    if (_pending[system] case final Future<Json> pending) return pending;
    final saved = cached(system);
    final updated = DateTime.tryParse('${saved?['updatedAt']}');
    final ttl = Duration(hours: system == 'BUS' ? 6 : 24);
    if (!refresh &&
        saved != null &&
        updated != null &&
        DateTime.now().difference(updated) < ttl) {
      return saved;
    }
    final task = _fetch(system, refresh);
    _pending[system] = task;
    try {
      return await task;
    } finally {
      _pending.remove(system);
    }
  }

  Future<Json> _fetch(String system, bool refresh) async {
    final result = await query(
      'official/directory/$system${refresh ? '?refresh=true' : ''}',
      null,
    );
    if (result['rows'] is! List ||
        (result['rows'] as List).isEmpty ||
        DateTime.tryParse('${result['updatedAt']}') == null) {
      throw const FormatException('Invalid transit directory');
    }
    _saved[system] = result;
    final write = prefs?.setString(_key(system), jsonEncode(result));
    if (write != null) unawaited(write.catchError((_) => false));
    return result;
  }
}

Future<Json?> _pickTransit(
  BuildContext context,
  TransitDirectories directories,
  String system, {
  String? excluded,
  bool includeAll = false,
}) => showModalBottomSheet<Json>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  builder: (sheet) => FractionallySizedBox(
    heightFactor: .85,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
      child: _TransitDirectoryList(
        directories: directories,
        system: system,
        excluded: excluded,
        includeAll: includeAll,
        onSelected: (row) => Navigator.pop(sheet, row),
      ),
    ),
  ),
);

class _TransitDirectoryList extends StatefulWidget {
  const _TransitDirectoryList({
    required this.directories,
    required this.system,
    required this.onSelected,
    this.excluded,
    this.includeAll = false,
  });

  final TransitDirectories directories;
  final String system;
  final ValueChanged<Json> onSelected;
  final String? excluded;
  final bool includeAll;

  @override
  State<_TransitDirectoryList> createState() => _TransitDirectoryListState();
}

class _TransitDirectoryListState extends State<_TransitDirectoryList> {
  Json? data;
  bool busy = false, failed = false;
  String filter = '';

  @override
  void initState() {
    super.initState();
    data = widget.directories.cached(widget.system);
    load();
  }

  Future<void> load({bool refresh = false}) async {
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final result = await widget.directories.load(
        widget.system,
        refresh: refresh,
      );
      if (mounted) setState(() => data = result);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String normalize(String value) =>
      value.trim().toUpperCase().replaceAll('台', '臺');

  @override
  Widget build(BuildContext context) {
    final bus = widget.system == 'BUS';
    final updated = DateTime.tryParse('${data?['updatedAt']}');
    final updateLabel = updated
        ?.toUtc()
        .add(const Duration(hours: 8))
        .toIso8601String()
        .substring(0, 16)
        .replaceFirst('T', ' ');
    final all = <String, dynamic>{'id': 'ALL', 'name': '目前有資料的車站'};
    final rows = [
      if (widget.includeAll && filter.isEmpty) all,
      for (final row in (data?['rows'] as List? ?? []).whereType<Json>())
        if (row['id'] != widget.excluded &&
            normalize('${row['id']} ${_directoryLabel(row)}').contains(filter))
          row,
    ];
    final noun = bus ? '公車路線' : '車站';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Column(
        children: [
          TextField(
            onChanged: (value) => setState(() => filter = normalize(value)),
            decoration: InputDecoration(
              filled: true,
              prefixIcon: const Icon(Icons.search),
              labelText: bus ? '搜尋路線或起迄站' : '搜尋站名或站碼',
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  [
                    if (failed) data == null ? '清單更新失敗' : '更新失敗，沿用上次清單',
                    if (updateLabel != null) '清單更新 $updateLabel（臺灣時間）',
                  ].join('\n'),
                ),
              ),
              TextButton.icon(
                onPressed: busy ? null : () => load(refresh: true),
                icon: const Icon(Icons.sync),
                label: const Text('更新清單'),
              ),
            ],
          ),
          if (busy) const LinearProgressIndicator(),
          Expanded(
            child: rows.isEmpty && data != null
                ? Center(child: Text('清單內查無符合的$noun'))
                : ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      return ListTile(
                        minTileHeight: bus ? 76 : null,
                        shape: Border(
                          bottom: BorderSide(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        tileColor: Theme.of(context).colorScheme.surface,
                        leading: bus
                            ? Container(
                                constraints: const BoxConstraints(maxWidth: 95),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                  horizontal: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xff3f565c),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Text(
                                  row['name'],
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              )
                            : null,
                        title: Text(
                          bus && row['detail'] is String
                              ? row['detail']
                              : row['name'],
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: bus
                            ? row['nearestStop'] == null
                                  ? null
                                  : Text(
                                      "最近站牌 ${row['nearestStop']} · ${row['distanceText']}",
                                    )
                            : switch (row['detail']) {
                                final String text => Text(text),
                                _ => null,
                              },
                        trailing: bus
                            ? row['towards'] == null
                                  ? const Icon(Icons.chevron_right)
                                  : Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          row['minutes'] == null
                                              ? '未發車'
                                              : "${row['minutes']} 分",
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleMedium,
                                        ),
                                        Text(
                                          row['minutes'] == null
                                              ? "首班 ${row['towards']}"
                                              : "往 ${row['towards']}",
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall,
                                        ),
                                      ],
                                    )
                            : row['id'] == 'ALL'
                            ? null
                            : Text(row['id'] as String),
                        onTap: () => widget.onSelected(row),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
