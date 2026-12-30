import 'dart:async';
import 'salon_theme.dart';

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
    final name = (person['name'] as String? ?? '').trim();
    return Card(
        child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: blocked
                ? const CircleAvatar(
                    backgroundColor: salonRose,
                    child: Icon(Icons.block, size: 18, color: salonWine))
                : name.isEmpty
                    ? const CircleAvatar(
                        backgroundColor: salonRose,
                        child: Icon(Icons.person_outline, color: salonInk))
                    : SalonInitials(name, radius: 20),
            title: Text(name.isEmpty ? 'İsimsiz kullanıcı' : name,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text([
              "${_roles[person['role']]} • ${_statuses[blocked]}",
              if ((person['salons'] ?? '') != '') person['salons'],
            ].join('\n'))));
  }

  Widget _results(AsyncSnapshot<_Json> snapshot) {
    if (snapshot.connectionState != ConnectionState.done)
      return const LinearProgressIndicator();
    if (snapshot.hasError)
      return Column(children: [
        const SalonEmpty('Kullanıcılar yüklenemedi.', Icons.cloud_off_outlined),
        TextButton(onPressed: _refresh, child: const Text('Tekrar dene'))
      ]);
    final data = snapshot.requireData;
    final total = data['total'] as int,
        blocked = data['blocked'] as int,
        count = data['matches'] as int;
    final pages = (count / 30).ceil();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
              gradient:
                  const LinearGradient(colors: [Color(0xff421925), salonWine]),
              borderRadius: BorderRadius.circular(16)),
          child: Text(
              'Toplam $total • Aktif ${total - blocked} • Engelli $blocked',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: Color(0xfffff4e9),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  height: 1.5))),
      const SizedBox(height: 16),
      if (count == 0)
        const SalonEmpty('Eşleşen kullanıcı yok.', Icons.person_search_outlined,
            hint: 'Adı veya filtreleri değiştirerek yeniden ara.')
      else
        Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 4),
            child: Text('$count sonuç',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurfaceVariant))),
      for (final person in data['users'] as List) _person(person),
      if (pages > 1 || _page > 0)
        Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                  tooltip: 'Önceki sayfa',
                  onPressed: _page > 0 ? () => _refresh(_page - 1) : null,
                  icon: const Icon(Icons.chevron_left)),
              Text('Sayfa ${_page + 1} / $pages'),
              IconButton(
                  tooltip: 'Sonraki sayfa',
                  onPressed:
                      _page + 1 < pages ? () => _refresh(_page + 1) : null,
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
                  style: IconButton.styleFrom(
                      backgroundColor: salonRose, foregroundColor: salonWine),
                  icon: const Icon(Icons.refresh),
                  onPressed: _refresh)
            ]),
            const SizedBox(height: 14),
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
            const SizedBox(height: 10),
            LayoutBuilder(builder: (context, constraints) {
              final split = constraints.maxWidth >
                  340 * MediaQuery.textScalerOf(context).scale(1);
              Widget field(Widget child) => Container(
                  width: split
                      ? (constraints.maxWidth - 10) / 2
                      : constraints.maxWidth,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant)),
                  child: DropdownButtonHideUnderline(child: child));
              return Wrap(spacing: 10, runSpacing: 8, children: [
                field(DropdownButton<String>(
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(16),
                    icon:
                        const Icon(Icons.expand_more_rounded, color: salonWine),
                    value: _role,
                    items: [
                      for (final role in _roles.entries)
                        DropdownMenuItem(
                            value: role.key, child: Text(role.value))
                    ],
                    onChanged: (value) {
                      _role = value ?? '';
                      _refresh();
                    })),
                field(DropdownButton<bool?>(
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(16),
                    icon:
                        const Icon(Icons.expand_more_rounded, color: salonWine),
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
                    })),
              ]);
            }),
            const SizedBox(height: 12),
            FutureBuilder<_Json>(
                future: _result, builder: (_, snapshot) => _results(snapshot))
          ]);
}
