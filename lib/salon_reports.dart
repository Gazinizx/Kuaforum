import 'package:flutter/material.dart';
import 'agenda.dart' show DataList, RowData, db, displayDate, rows, states, uid;

Future<List<RowData>> _loadOwned() async {
  final salons = await db.from('businesses').select('id').eq('owner_id', uid);
  final ids = salons.map((s) => s['id']).toSet();
  if (ids.isEmpty) return [];
  // The RPC can also return personal bookings made at other salons.
  return rows(await db.rpc('salon_appointments'))
      .where((a) => ids.contains(a['business_id']))
      .toList();
}

DateTime _turkishDay(DateTime instant) {
  final t = instant.toUtc().add(const Duration(hours: 3));
  return DateTime(t.year, t.month, t.day);
}

String _money(Iterable<RowData> completed) {
  final cents =
      completed.fold<int>(0, (n, a) => n + ((a['price'] as num) * 100).round());
  return '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')} ₺';
}

String _lower(String s) =>
    s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

Map<String, List<RowData>> _group(Iterable<RowData> records, String field) {
  final groups = <String, List<RowData>>{};
  for (final row in records) {
    final key = row[field] as String? ??
        'unknown:${row[field.replaceFirst('_id', '_name')]}';
    groups.putIfAbsent(key, () => []).add(row);
  }
  return groups;
}

class SalonReports extends StatefulWidget {
  const SalonReports({super.key, this.load = _loadOwned, this.clock});
  final DateTime Function()? clock;
  final Future<List<RowData>> Function() load;

  @override
  State<SalonReports> createState() => _SalonReportsState();
}

class _SalonReportsState extends State<SalonReports> {
  final search = TextEditingController();
  String? salon;
  DateTimeRange? dates;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  DateTime get today => _turkishDay(widget.clock?.call() ?? DateTime.now());

  Future<void> pickDates() async {
    final selected = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2000),
        lastDate: DateTime(today.year + 2, 12, 31),
        currentDate: today,
        initialDateRange: dates,
        helpText: 'Randevu tarihleri',
        saveText: 'Uygula',
        confirmText: 'Uygula',
        cancelText: 'Vazgeç');
    if (mounted && selected != null) setState(() => dates = selected);
  }

  Widget ranking(String title, String field, List<RowData> done) {
    final groups = _group(done, '${field}_id').values.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return Card(
        child: ExpansionTile(
      title: Text(title),
      subtitle: Text(
          '${groups.first.first['${field}_name']} • ${groups.first.length} işlem'),
      children: [
        for (final group in groups)
          ListTile(
            title: Text(group.first['${field}_name']),
            subtitle: Text('${group.length} işlem • ${_money(group)}'),
          )
      ],
    ));
  }

  @override
  Widget build(BuildContext context) => DataList(
      load: widget.load,
      content: (context, data, refresh) {
        final names = {
          for (final row in data)
            row['business_id'] as String: row['business_name'] as String
        };
        final selected = names.containsKey(salon) ? salon : null;
        final range = dates;
        final current = today;
        final monday = DateTime(
            current.year, current.month, current.day - current.weekday + 1);
        final periods = {
          'Bugün': DateTimeRange(start: current, end: current),
          'Bu hafta': DateTimeRange(
              start: monday,
              end: DateTime(monday.year, monday.month, monday.day + 6)),
          'Bu ay': DateTimeRange(
              start: DateTime(current.year, current.month),
              end: DateTime(current.year, current.month + 1, 0)),
        };
        final filtered = data.where((a) {
          if (selected != null && selected != a['business_id']) return false;
          if (range == null) return true;
          final day = _turkishDay(DateTime.parse(a['starts_at']));
          return !day.isBefore(range.start) && !day.isAfter(range.end);
        }).toList();
        final done = filtered.where((a) => a['status'] == 'completed').toList();
        int count(String status) =>
            filtered.where((a) => a['status'] == status).length;
        final customers = _group(filtered, 'customer_id');
        final term = _lower(search.text.trim());
        final matches = customers.entries
            .where((entry) =>
                _lower(entry.value.first['customer_name']).contains(term))
            .toList();
        final heading = Theme.of(context).textTheme.titleLarge;
        String day(DateTime t) => '${t.day}.${t.month}.${t.year}';
        return [
          Row(children: [
            Expanded(child: Text('Salon raporu', style: heading)),
            IconButton(
                onPressed: refresh,
                tooltip: 'Yenile',
                icon: const Icon(Icons.refresh)),
          ]),
          if (names.length > 1)
            DropdownButton<String>(
                value: selected ?? '',
                isExpanded: true,
                items: [
                  const DropdownMenuItem(
                      value: '', child: Text('Tüm salonlar')),
                  for (final e in names.entries)
                    DropdownMenuItem(
                        value: e.key,
                        child: Text(e.value,
                            maxLines: 1, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => salon = v)),
          Wrap(spacing: 8, children: [
            for (final period in periods.entries)
              ChoiceChip(
                label: Text(period.key),
                selected: range == period.value,
                onSelected: (v) =>
                    setState(() => dates = v ? period.value : null),
              ),
          ]),
          Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                    onPressed: pickDates,
                    icon: const Icon(Icons.date_range),
                    label: Text(range == null
                        ? 'Tarih aralığı'
                        : '${day(range.start)} – ${day(range.end)}')),
                if (range != null)
                  TextButton(
                      onPressed: () => setState(() => dates = null),
                      child: const Text('Tüm tarihler')),
              ]),
          const SizedBox(height: 10),
          if (filtered.isEmpty)
            const Text('Bu dönemde randevu yok.')
          else ...[
            Card(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Tamamlanan hizmetlerin toplamı'),
                          Text(_money(done),
                              style:
                                  Theme.of(context).textTheme.headlineMedium),
                          Text(
                              '${done.length} işlem • ${customers.length} müşteri • ${filtered.length} randevu'),
                          const SizedBox(height: 8),
                          const Text(
                              'Eski randevularda kayıtlı fiyat yoksa güncel hizmet bedeli kullanılır. Tahsilatlar takip edilmez.'),
                        ]))),
            Wrap(spacing: 8, children: [
              for (final status in [
                'cancelled',
                'no_show',
                'rejected',
                'pending',
                'confirmed'
              ])
                Chip(label: Text('${states[status]} · ${count(status)}')),
            ]),
            if (done.isNotEmpty) ...[
              ranking('En çok yapılan hizmetler', 'service', done),
              ranking('Çalışanlara göre işlemler', 'staff', done),
            ],
            const SizedBox(height: 20),
            Text('Müşteri geçmişi', style: heading),
            const SizedBox(height: 10),
          ],
          if (filtered.isNotEmpty || search.text.isNotEmpty)
            TextField(
                controller: search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    labelText: 'Müşteri ara',
                    suffixIcon: search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Temizle',
                            onPressed: () => setState(search.clear),
                            icon: const Icon(Icons.clear)))),
          if (matches.isEmpty && filtered.isNotEmpty)
            const ListTile(title: Text('Müşteri bulunamadı.')),
          for (final entry in matches)
            Card(
                key: ValueKey(entry.key),
                child: ExpansionTile(
                  title: Text(entry.value.first['customer_name']),
                  subtitle: Text(
                      '${entry.value.length} randevu • ${_money(entry.value.where((a) => a['status'] == 'completed'))}'),
                  children: [
                    for (final row in entry.value)
                      ListTile(
                        title: Text(
                            '${row['service_name']} • ${states[row['status']]}'),
                        subtitle: Text(
                            '${displayDate(row['starts_at'])}\n${row['business_name']} • ${row['staff_name']} • ${_money([
                              row
                            ])}'),
                      )
                  ],
                )),
        ];
      });
}
