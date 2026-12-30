import 'salon_theme.dart';
import 'customer.dart' show salonSlotLabel;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef RowData = Map<String, dynamic>;
SupabaseClient get db => Supabase.instance.client;
String get uid => db.auth.currentUser!.id;
List<RowData> rows(dynamic value) => List<RowData>.from(value as List);

DateTime _turkeyTime(DateTime instant) =>
    instant.toUtc().add(const Duration(hours: 3));

String _dayLabel(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

String displayDate(String timestamp) {
  final t = _turkeyTime(DateTime.parse(timestamp));
  String pad(int n) => n.toString().padLeft(2, '0');
  return '${_dayLabel(t)} • ${pad(t.hour)}:${pad(t.minute)}';
}

const states = {
  'pending': 'Onay bekliyor',
  'confirmed': 'Onaylandı',
  'cancelled': 'İptal edildi',
  'rejected': 'Reddedildi',
  'completed': 'Tamamlandı',
  'no_show': 'Gelmedi'
};

List<String> availableActions(String status, bool customer, bool started) {
  if (status == 'pending')
    return customer ? ['cancelled'] : [if (!started) 'confirmed', 'rejected'];
  if (status == 'confirmed')
    return [
      if (!started) 'cancelled',
      if (started && !customer) ...['completed', 'no_show']
    ];
  return [];
}

class DataList extends StatefulWidget {
  final Future<List<RowData>> Function() load;
  final List<Widget> Function(
      BuildContext, List<RowData>, Future<void> Function()) content;
  const DataList({super.key, required this.load, required this.content});
  @override
  State<DataList> createState() => _DataListState();
}

class _DataListState extends State<DataList> {
  late Future<List<RowData>> future = Future.sync(widget.load);
  Future<void> refresh() async {
    if (!mounted) return;
    setState(() {
      future = Future.sync(widget.load);
    });
    try {
      await future;
    } catch (_) {/* FutureBuilder displays reload action */}
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<RowData>>(
      future: future,
      builder: (context, s) {
        if (s.connectionState != ConnectionState.done)
          return const Center(
              child: CircularProgressIndicator(
                  semanticsLabel: 'Liste yükleniyor'));
        if (s.hasError)
          return Center(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('Liste yüklenemedi. Bağlantını kontrol et.',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                        onPressed: refresh,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Yeniden dene')),
                  ])));
        return RefreshIndicator(
            onRefresh: refresh,
            child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: widget.content(context, s.data!, refresh)));
      });
}

Future<bool> confirm(BuildContext context, String text) async =>
    await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(title: Text(text), actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('Vazgeç')),
              FilledButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('Onayla'))
            ])) ??
    false;

Future<void> perform(BuildContext context, Future<dynamic> Function() action,
    Future<void> Function() refresh) async {
  try {
    await action();
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Kaydedildi.')));
      await refresh();
    }
  } catch (_) {
    if (context.mounted)
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text('İşlem yapılamadı. Bilgileri ve bağlantını kontrol et.')));
  }
}

enum _Range {
  all('Tüm tarihler'),
  day('Gün'),
  week('Hafta');

  const _Range(this.label);
  final String label;
}

class Agenda extends StatefulWidget {
  final bool owner;
  final Future<List<RowData>> Function()? load;
  final String? viewerId;
  final DateTime Function()? clock;
  const Agenda(
      {super.key, this.owner = false, this.load, this.viewerId, this.clock});
  @override
  State<Agenda> createState() => _AgendaState();
}

class _AgendaState extends State<Agenda> {
  final search = TextEditingController();
  _Range range = _Range.all;
  DateTime get now => widget.clock?.call() ?? DateTime.now();
  String get viewer => widget.viewerId ?? uid;

  // UTC midnights represent calendar dates, independent of device DST.
  DateTime get today {
    final local = _turkeyTime(now);
    return DateTime.utc(local.year, local.month, local.day);
  }

  late DateTime anchor = today;
  DateTime get first => range == _Range.week
      ? anchor.subtract(Duration(days: anchor.weekday - DateTime.monday))
      : anchor;
  int get span => range == _Range.week ? 7 : 1;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> pickDate() async {
    final day = await showDatePicker(
        context: context,
        initialDate: anchor,
        currentDate: today,
        firstDate: DateTime(anchor.year - 100),
        lastDate: DateTime(anchor.year + 100, 12, 31),
        helpText: 'Randevu tarihi • TSİ',
        cancelText: 'Vazgeç',
        confirmText: 'Seç');
    if (day != null && mounted)
      setState(() => anchor = DateTime.utc(day.year, day.month, day.day));
  }

  Widget calendar() {
    final end = first.add(Duration(days: span - 1));
    final label = range == _Range.week
        ? '${_dayLabel(first)} – ${_dayLabel(end)}'
        : _dayLabel(first);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 6, children: [
        for (final value in _Range.values)
          ChoiceChip(
              showCheckmark: false,
              label: Text(value.label),
              selected: range == value,
              onSelected: (_) => setState(() => range = value)),
      ]),
      if (range != _Range.all) ...[
        Row(children: [
          IconButton(
              tooltip: 'Önceki dönem',
              icon: const Icon(Icons.chevron_left),
              onPressed: () => setState(
                  () => anchor = anchor.subtract(Duration(days: span)))),
          Expanded(
              child: TextButton(
                  onPressed: pickDate,
                  child: Text(label, textAlign: TextAlign.center))),
          IconButton(
              tooltip: 'Sonraki dönem',
              icon: const Icon(Icons.chevron_right),
              onPressed: () =>
                  setState(() => anchor = anchor.add(Duration(days: span)))),
        ]),
        Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              const Text('Türkiye saati (TSİ)'),
              TextButton(
                  onPressed: () => setState(() => anchor = today),
                  child: Text(range == _Range.week ? 'Bu hafta' : 'Bugün')),
            ]),
      ],
    ]);
  }

  Future<void> move(RowData a, Future<void> Function() refresh) async {
    final now = DateTime.now().toUtc().add(const Duration(hours: 3));
    final today = DateTime(now.year, now.month, now.day);
    final day = await showDatePicker(
        context: context,
        firstDate: today,
        lastDate: DateTime(today.year, today.month, today.day + 90),
        helpText: 'Yeni tarih • Türkiye saati',
        cancelText: 'Vazgeç',
        confirmText: 'Saatleri gör');
    if (day == null || !mounted) return;
    final start = await showModalBottomSheet<DateTime>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
            child: DataList(
                load: () async {
                  final times = await db.rpc<List>('salon_reschedule_slots',
                      params: {
                        'p_id': a['id'],
                        'p_day': day.toIso8601String().split('T').first
                      });
                  return [
                    for (final t in times.cast<String>())
                      {'time': DateTime.parse(t)}
                  ];
                },
                content: (c, list, _) => [
                      Text(
                          '${day.day}.${day.month}.${day.year} • Türkiye saati',
                          style: Theme.of(c).textTheme.titleMedium),
                      const SizedBox(height: 12),
                      if (list.isEmpty)
                        const Text(
                            'Uygun saat bulunamadı. Başka bir gün seçebilirsin.'),
                      Wrap(spacing: 8, children: [
                        for (final row in list)
                          OutlinedButton(
                              onPressed: () => Navigator.pop(c, row['time']),
                              child: Text(salonSlotLabel(row['time'])))
                      ])
                    ])));
    if (start == null || !mounted) return;
    final accept = await confirm(context,
        'Randevun ${displayDate(start.toUtc().toIso8601String())} (TSİ) olarak değiştirilsin mi? Eski saatin boşalacak ve yeniden salon onayı gerekecek.');
    if (!accept || !mounted) return;
    try {
      await db.rpc('salon_reschedule', params: {
        'p_id': a['id'],
        'p_start': start.toUtc().toIso8601String()
      });
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Yeni saat için talebin gönderildi.')));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e is PostgrestException && e.code == 'P0101'
                ? 'Hizmet değiştiği için saat değiştirilemedi. Salonla iletişime geç.'
                : 'Değişiklik doğrulanamadı. Takvimini kontrol et.')));
    }
    await refresh();
  }

  String _normalize(String value) => value
      .toLowerCase()
      .replaceAll('ı', 'i')
      .replaceAll('İ', 'i')
      .replaceAll('\u0307', '')
      .replaceAll('ş', 's')
      .replaceAll('ç', 'c')
      .replaceAll('ğ', 'g')
      .replaceAll('ü', 'u')
      .replaceAll('ö', 'o');

  String filter = 'Aktif';
  String query = '';
  Future<void> review(RowData a, Future<void> Function() refresh) async {
    int score = 5;
    String note = '';
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, change) => AlertDialog(
                    title: const Text('Hizmeti değerlendir'),
                    content: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      Wrap(children: [
                        for (int i = 1; i <= 5; i++)
                          IconButton(
                              tooltip: '$i yıldız',
                              onPressed: () => change(() => score = i),
                              icon: Icon(
                                  i <= score ? Icons.star : Icons.star_border,
                                  color: Colors.amber.shade800))
                      ]),
                      TextField(
                          maxLength: 500,
                          decoration: const InputDecoration(
                              labelText: 'Herkese açık yorum'),
                          onChanged: (v) => note = v.trim())
                    ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: const Text('Vazgeç')),
                      FilledButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('Paylaş'))
                    ])));
    if (ok == true && mounted)
      await perform(
          context,
          () => db.rpc('salon_review',
              params: {'p_id': a['id'], 'p_rating': score, 'p_comment': note}),
          refresh);
  }

  @override
  Widget build(BuildContext context) => DataList(
      load: widget.load ?? () async => rows(await db.rpc('salon_appointments')),
      content: (c, list, refresh) {
        final start = first;
        final end = start.add(Duration(days: span));
        final period = range == _Range.all
            ? list
            : list.where((a) {
                final time = _turkeyTime(DateTime.parse(a['starts_at']));
                return !time.isBefore(start) && time.isBefore(end);
              }).toList();
        final visible = period.where((a) {
          final active = ['pending', 'confirmed'].contains(a['status']);
          return (filter == 'Tümü' || active == (filter == 'Aktif')) &&
              _normalize([
                a['business_name'],
                a['customer_name'],
                a['staff_name'],
                a['service_name'],
                displayDate(a['starts_at'])
              ].join(' '))
                  .contains(query);
        }).toList()
          ..sort((a, b) =>
              DateTime.parse(a['starts_at'])
                  .compareTo(DateTime.parse(b['starts_at'])) *
              (filter == 'Aktif' ? 1 : -1));
        final completed = period.where(
            (a) => a['status'] == 'completed' && a['customer_id'] != viewer);
        return [
          const SalonHeading('Randevular', Icons.calendar_month_rounded),
          const SizedBox(height: 8),
          calendar(),
          if (widget.owner)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                        '${completed.length} tamamlanan işlem • ${completed.fold<num>(0, (n, a) => n + (a['price'] as num))} TL hizmet bedeli\n${completed.map((a) => a['customer_id']).toSet().length} farklı müşteri'))),
          const SizedBox(height: 8),
          TextField(
              controller: search,
              onChanged: (v) => setState(() => query = _normalize(v.trim())),
              decoration: InputDecoration(
                  suffixIcon: search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Aramayı temizle',
                          icon: const Icon(Icons.clear),
                          onPressed: () => setState(() {
                                query = '';
                                search.clear();
                              })),
                  prefixIcon: const Icon(Icons.search),
                  hintText: 'Ad, hizmet veya tarih ara')),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final label in ['Aktif', 'Geçmiş', 'Tümü'])
              ChoiceChip(
                  label: Text(label),
                  selected: filter == label,
                  onSelected: (_) => setState(() => filter = label))
          ]),
          if (visible.isEmpty)
            const SalonEmpty(
                'Bu seçimde randevu yok.', Icons.event_available_outlined,
                hint: 'Başka bir tarih veya durum seçebilirsin.'),
          for (final a in visible) appointment(a, refresh)
        ];
      });
  Widget appointment(RowData a, Future<void> Function() refresh) {
    final customer = a['customer_id'] == viewer;
    final started = !DateTime.parse(a['starts_at']).isAfter(now);
    final actions = availableActions(a['status'], customer, started);
    const labels = {
      'confirmed': 'Kabul et',
      'cancelled': 'İptal et',
      'rejected': 'Reddet',
      'completed': 'Tamamla',
      'no_show': 'Gelmedi'
    };
    final (tone, symbol) = switch (a['status']) {
      'confirmed' || 'completed' => (
          const Color(0xff216343),
          Icons.check_circle_outline
        ),
      'pending' => (const Color(0xff864512), Icons.schedule),
      _ => (salonWine, Icons.event_busy_outlined),
    };
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    DecoratedBox(
                        decoration: BoxDecoration(
                            color: tone.withValues(alpha: .09),
                            borderRadius: BorderRadius.circular(16)),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            child: Text.rich(
                                TextSpan(children: [
                                  WidgetSpan(
                                      alignment: PlaceholderAlignment.middle,
                                      child:
                                          Icon(symbol, color: tone, size: 16)),
                                  TextSpan(
                                      text: "  ${states[a['status']] ?? ''}")
                                ]),
                                style: TextStyle(
                                    color: tone,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13)))),
                    Text(
                        '${displayDate(a['starts_at'])} – ${displayDate(a['ends_at']).split(' ').last} (TSİ)',
                        style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: salonInk)),
                  ]),
              const SizedBox(height: 10),
              Text(a['business_name'],
                  style: Theme.of(context).textTheme.titleMedium),
              Text("${a['service_name']} • ${a['price']} TL",
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, color: salonWine)),
              const SizedBox(height: 4),
              Text("Uzman: ${a['staff_name']}"),
              if (!customer) Text("Müşteri: ${a['customer_name']}"),
              if (a['rating'] != null)
                Text("★ ${a['rating']}  ${a['comment'] ?? ''}"),
              Wrap(children: [
                if (customer &&
                    !started &&
                    a['can_reschedule'] != false &&
                    actions.contains('cancelled'))
                  TextButton(
                      onPressed: () => move(a, refresh),
                      child: const Text('Tarihi değiştir')),
                for (final key in actions)
                  TextButton(
                      onPressed: () async {
                        if (await confirm(context,
                                '${labels[key]} işlemini onaylıyor musun?') &&
                            mounted) {
                          await perform(
                              context,
                              () => db.rpc('salon_status',
                                  params: {'p_id': a['id'], 'p_status': key}),
                              refresh);
                        }
                      },
                      child: Text(labels[key]!)),
                if (customer &&
                    a['status'] == 'completed' &&
                    a['rating'] == null)
                  FilledButton(
                      onPressed: () => review(a, refresh),
                      child: const Text('Değerlendir'))
              ])
            ])));
  }
}

class Notices extends StatefulWidget {
  const Notices({super.key, this.load, this.markRead});
  final Future<List<RowData>> Function()? load;
  final Future<void> Function(String? id)? markRead;

  @override
  State<Notices> createState() => _NoticesState();
}

class _NoticesState extends State<Notices> {
  bool _saving = false;

  Future<void> _read(String? id, Future<void> Function() refresh) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      if (widget.markRead != null) {
        await widget.markRead!(id);
      } else {
        final update = db
            .from('salon_notifications')
            .update({'is_read': true})
            .eq('user_id', uid)
            .eq('is_read', false);
        if (id == null) {
          await update;
        } else {
          await update.eq('id', id);
        }
      }
      await refresh();
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Bildirimler güncellenemedi. Tekrar dene.')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => DataList(
      load: widget.load ??
          () async => await db
              .from('salon_notifications')
              .select()
              .eq('user_id', uid)
              .order('created_at', ascending: false)
              .limit(100),
      content: (c, list, refresh) {
        final unread = list.where((n) => n['is_read'] == false).length;
        return [
          if (list.isEmpty)
            const SalonEmpty(
                'Henüz bildirim yok.', Icons.notifications_none_rounded)
          else ...[
            SalonHeading(
                unread == 0
                    ? 'Son bildirimler'
                    : 'Son bildirimler • $unread okunmadı',
                Icons.notifications_outlined),
            if (unread > 0)
              TextButton.icon(
                  onPressed: _saving ? null : () => _read(null, refresh),
                  icon: const Icon(Icons.done_all),
                  label: const Text('Tümünü okundu olarak işaretle')),
            const SizedBox(height: 8),
          ],
          for (final n in list)
            Card(
                clipBehavior: Clip.antiAlias,
                color: n['is_read'] ? Colors.white : const Color(0xffffedf1),
                child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    leading: Icon(
                        n['is_read']
                            ? Icons.drafts_outlined
                            : Icons.mark_email_unread_outlined,
                        color: n['is_read'] ? null : salonWine,
                        semanticLabel: n['is_read'] ? 'Okundu' : 'Okunmadı'),
                    title: Text(n['title'] ?? n['body'],
                        style: TextStyle(
                            fontWeight: n['is_read']
                                ? FontWeight.w500
                                : FontWeight.w700)),
                    subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (n['title'] != null && n['title'] != n['body'])
                            Text(n['body'] ?? ''),
                          const SizedBox(height: 6),
                          Text(displayDate(n['created_at']),
                              style: Theme.of(c).textTheme.bodySmall),
                        ]),
                    onTap: n['is_read'] || _saving
                        ? null
                        : () => _read(n['id'], refresh)))
        ];
      });
}
