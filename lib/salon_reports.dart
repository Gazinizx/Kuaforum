import 'package:flutter/material.dart';
import 'salon_theme.dart';
import 'management.dart' show SalonPanel;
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

class _Summary extends StatelessWidget {
  const _Summary(this.done, this.customers, this.total);
  final List<RowData> done;
  final int customers;
  final int total;

  @override
  Widget build(BuildContext context) {
    final ratio = done.length / total;
    return SalonPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Tamamlanan hizmetlerin toplamı',
          style: TextStyle(
              color: Color(0xFFFFE1CE),
              fontWeight: FontWeight.w600,
              fontSize: 13)),
      const SizedBox(height: 10),
      FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(_money(done),
              style: const TextStyle(
                  fontFamily: 'Bodoni',
                  fontFamilyFallback: ['Manrope'],
                  fontSize: 38,
                  fontWeight: FontWeight.w600,
                  height: 1.1,
                  color: Colors.white))),
      const SizedBox(height: 14),
      ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: LinearProgressIndicator(
              semanticsLabel: 'Tamamlanan randevu oranı',
              value: ratio,
              minHeight: 5,
              color: const Color(0xFFF8CCAD),
              backgroundColor: Colors.white24)),
      const SizedBox(height: 10),
      Text('${done.length} işlem • $customers müşteri • $total randevu',
          style: const TextStyle(color: Colors.white, fontSize: 13)),
    ]));
  }
}

class _StatusLabel extends StatelessWidget {
  const _StatusLabel(this.status, this.count);
  final String status;
  final int count;
  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'confirmed' => const Color(0xFF21634F),
      'pending' => const Color(0xFF895113),
      _ => salonWine,
    };
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
            color: color.withValues(alpha: .075),
            borderRadius: BorderRadius.circular(12)),
        child: Text('${states[status]} · $count',
            style: TextStyle(
                color: color, fontSize: 12, fontWeight: FontWeight.w600)));
  }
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
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
            shape: const Border(),
            collapsedShape: const Border(),
            leading: Icon(
                field == 'staff'
                    ? Icons.people_outline_rounded
                    : Icons.content_cut_rounded,
                color: salonWine,
                size: 21),
            title: Text(title),
            subtitle: Text(
                '${groups.first.first['${field}_name']} • ${groups.first.length} işlem'),
            children: [
              for (final group in groups)
                ListTile(
                  title: Text(group.first['${field}_name'] ?? 'Belirtilmedi'),
                  subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('${group.length} işlem • ${_money(group)}'),
                        const SizedBox(height: 7),
                        ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                                semanticsLabel: 'İşlemler içindeki payı',
                                color: salonWine,
                                backgroundColor: salonRose,
                                value: group.length / done.length)),
                      ]),
                ),
              const SizedBox(height: 12)
            ]));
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
        const heading = TextStyle(
            fontFamily: 'Bodoni',
            fontWeight: FontWeight.w600,
            fontSize: 25,
            height: 1.15,
            color: salonInk);
        String day(DateTime t) => '${t.day}.${t.month}.${t.year}';
        return [
          Row(children: [
            const Expanded(child: Text('Genel bakış', style: heading)),
            IconButton(
                onPressed: refresh,
                tooltip: 'Yenile',
                icon: const Icon(Icons.refresh)),
          ]),
          if (names.length > 1)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: DropdownButtonFormField<String>(
                    key: ValueKey(selected),
                    initialValue: selected ?? '',
                    decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.storefront_outlined),
                        labelText: 'Salon'),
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
                    onChanged: (v) => setState(() => salon = v))),
          Wrap(spacing: 8, children: [
            for (final period in periods.entries)
              ChoiceChip(
                showCheckmark: false,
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
            const SalonEmpty(
                'Bu dönemde randevu yok.', Icons.calendar_today_outlined,
                hint: 'Başka bir tarih aralığı seçebilirsin.')
          else ...[
            _Summary(done, customers.length, filtered.length),
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                    'Eski randevularda kayıtlı fiyat yoksa güncel hizmet bedeli kullanılır. Tahsilatlar takip edilmez.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        height: 1.45,
                        color:
                            Theme.of(context).colorScheme.onSurfaceVariant))),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final status in [
                'confirmed',
                'pending',
                'cancelled',
                'no_show',
                'rejected'
              ])
                if (count(status) > 0) _StatusLabel(status, count(status)),
            ]),
            const SizedBox(height: 12),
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
            const SalonEmpty(
                'Müşteri bulunamadı.', Icons.person_search_outlined),
          for (final entry in matches)
            Card(
                key: ValueKey(entry.key),
                child: ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  leading: const CircleAvatar(
                      radius: 17,
                      backgroundColor: salonRose,
                      child: Icon(Icons.person_outline_rounded,
                          color: salonWine, size: 19)),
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
