import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef _Json = Map<String, dynamic>;
const _roles = {
  '': 'Tüm roller',
  'customer': 'Müşteri',
  'employee': 'Çalışan',
  'business_owner': 'İşletme sahibi',
  'admin': 'Yönetici'
};
const _statuses = {null: 'Tüm durumlar', false: 'Aktif', true: 'Engelli'};

Future<_Json> _loadDirectory(_Json params) async =>
    await Supabase.instance.client.rpc('salon_directory', params: params)
        as _Json;

class AdminDirectory extends StatefulWidget {
  const AdminDirectory({super.key, this.load = _loadDirectory});
  final Future<_Json> Function(_Json params) load;

  @override
  State<AdminDirectory> createState() => _AdminDirectoryState();
}

class _AdminDirectoryState extends State<AdminDirectory> {
  String _query = '', _role = '';
  bool? _blocked;
  int _page = 0;
  final _scroll = ScrollController();
  Timer? _delay;
  late Future<_Json> _result = _fetch();

  Future<_Json> _fetch() => widget.load({
        'p_search': _query.trim(),
        'p_role': _role,
        'p_blocked': _blocked,
        'p_page': _page
      });

  void _refresh([int page = 0]) {
    _delay?.cancel();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _page = page;
      _result = _fetch();
    });
  }

  @override
  void dispose() {
    _delay?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Widget _person(_Json person) {
    final blocked = person['blocked'] as bool;
    return Card(
        color: Colors.white,
        elevation: 0,
        child: ListTile(
            leading: Icon(blocked ? Icons.block : Icons.person_outline),
            title: Text(person['name'],
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text([
              "${_roles[person['role']]} • ${_statuses[blocked]}",
              if (person['salons'] != '') person['salons'],
            ].join('\n'))));
  }

  Widget _results(AsyncSnapshot<_Json> snapshot) {
    if (snapshot.connectionState != ConnectionState.done)
      return const LinearProgressIndicator();
    if (snapshot.hasError)
      return Column(children: [
        const Text('Kullanıcılar yüklenemedi.'),
        TextButton(onPressed: _refresh, child: const Text('Tekrar dene'))
      ]);
    final data = snapshot.requireData;
    final total = data['total'] as int,
        blocked = data['blocked'] as int,
        count = data['matches'] as int;
    final pages = (count / 30).ceil();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Toplam $total • Aktif ${total - blocked} • Engelli $blocked',
          style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 10),
      Text(count == 0 ? 'Eşleşen kullanıcı yok.' : '$count sonuç'),
      for (final person in data['users'] as List) _person(person),
      if (pages > 1 || _page > 0)
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(
              tooltip: 'Önceki sayfa',
              onPressed: _page > 0 ? () => _refresh(_page - 1) : null,
              icon: const Icon(Icons.chevron_left)),
          Text('Sayfa ${_page + 1} / $pages'),
          IconButton(
              tooltip: 'Sonraki sayfa',
              onPressed: _page + 1 < pages ? () => _refresh(_page + 1) : null,
              icon: const Icon(Icons.chevron_right))
        ])
    ]);
  }

  @override
  Widget build(BuildContext context) => ListView(
          controller: _scroll,
          padding: const EdgeInsets.all(16),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            Row(children: [
              Expanded(
                  child: Text('Kullanıcılar',
                      style: Theme.of(context).textTheme.headlineSmall)),
              IconButton(
                  tooltip: 'Yenile',
                  icon: const Icon(Icons.refresh),
                  onPressed: _refresh)
            ]),
            TextField(
              maxLength: 100,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                  counterText: '',
                  prefixIcon: Icon(Icons.search),
                  labelText: 'Ad veya salon ara'),
              onChanged: (value) {
                _query = value;
                _delay?.cancel();
                _delay = Timer(const Duration(milliseconds: 350), _refresh);
              },
              onSubmitted: (_) => _refresh(),
            ),
            Wrap(spacing: 18, children: [
              DropdownButton<String>(
                  value: _role,
                  items: [
                    for (final role in _roles.entries)
                      DropdownMenuItem(value: role.key, child: Text(role.value))
                  ],
                  onChanged: (value) {
                    _role = value ?? '';
                    _refresh();
                  }),
              DropdownButton<bool?>(
                  value: _blocked,
                  hint: const Text('Tüm durumlar'),
                  items: [
                    for (final status in _statuses.entries)
                      DropdownMenuItem(
                          value: status.key, child: Text(status.value))
                  ],
                  onChanged: (value) {
                    _blocked = value;
                    _refresh();
                  }),
            ]),
            const SizedBox(height: 12),
            FutureBuilder<_Json>(
                future: _result, builder: (_, snapshot) => _results(snapshot))
          ]);
}
