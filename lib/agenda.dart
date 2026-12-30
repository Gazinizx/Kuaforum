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
                    const SalonEmpty(
                        'Liste yüklenemedi. Bağlantını kontrol et.',
                        Icons.cloud_off_outlined),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                        onPressed: refresh,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Yeniden dene')),
                  ])));
        return RefreshIndicator(
            onRefresh: refresh,
            child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: widget.content(context, s.data!, refresh)));
      });
}

Future<bool> confirm(BuildContext context, String text) async =>
    await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                scrollable: true,
                icon: const Icon(Icons.task_alt_rounded, color: salonWine),
                title: const Text('İşlem onayı'),
                content: Text(text,
                    textAlign: TextAlign.center,
                    style: const TextStyle(height: 1.5)),
                actions: [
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
      Material(
          color: salonRose,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
              padding: const EdgeInsets.all(4),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                for (final value in _Range.values)
                  Expanded(
                      flex: value == _Range.all ? 5 : 3,
                      child: Semantics(
                          button: true,
                          selected: value == range,
                          child: InkWell(
                              borderRadius: BorderRadius.circular(13),
                              onTap: () => setState(() => range = value),
                              child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  alignment: Alignment.center,
                                  constraints:
                                      const BoxConstraints(minHeight: 46),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4, vertical: 8),
                                  decoration: BoxDecoration(
                                      color: value == range
                                          ? salonWine
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(13)),
                                  child: Text(value.label,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: value == range
                                              ? Colors.white
                                              : salonWine)))))),
              ]))),
      if (range != _Range.all) ...[
        const SizedBox(height: 8),
        Row(children: [
          IconButton(
              tooltip: 'Önceki dönem',
              icon: const Icon(Icons.chevron_left),
              onPressed: () => setState(
                  () => anchor = anchor.subtract(Duration(days: span)))),
          Expanded(
              child: TextButton(
                  onPressed: pickDate,
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  child: Text(label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13)))),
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
              Text('TSİ', style: Theme.of(context).textTheme.bodySmall),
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
                      const SalonHeading(
                          'Yeni saat seç', Icons.schedule_rounded),
                      const SizedBox(height: 8),
                      Text(
                          '${day.day}.${day.month}.${day.year} • Türkiye saati',
                          style: Theme.of(c).textTheme.titleMedium),
                      const SizedBox(height: 12),
                      if (list.isEmpty)
                        const SalonEmpty(
                            'Uygun saat bulunamadı.', Icons.event_busy_outlined,
                            hint: 'Başka bir gün seçebilirsin.'),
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
                      Text("${a['business_name']} • ${a['service_name']}",
                          textAlign: TextAlign.center),
                      const SizedBox(height: 8),
                      Row(children: [
                        for (int i = 1; i <= 5; i++)
                          Expanded(
                              child: Semantics(
                                  selected: i <= score,
                                  child: IconButton(
                                      padding: EdgeInsets.zero,
                                      tooltip: '$i yıldız',
                                      onPressed: () => change(() => score = i),
                                      icon: Icon(
                                          i <= score
                                              ? Icons.star_rounded
                                              : Icons.star_border_rounded,
                                          size: 28,
                                          color: const Color(0xffaf701d)))))
                      ]),
                      const SizedBox(height: 12),
                      TextField(
                          maxLines: 4,
                          minLines: 2,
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
          const SizedBox(height: 14),
          calendar(),
          if (widget.owner) ...[
            const SizedBox(height: 12),
            Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: const LinearGradient(
                        colors: [Color(0xff411b27), salonWine])),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Hizmet bedeli',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xffffe2cc))),
                      Text(
                          "${completed.fold<num>(0, (n, a) => n + (a['price'] as num))} TL",
                          style: const TextStyle(
                              fontFamily: 'Bodoni',
                              fontWeight: FontWeight.w600,
                              fontSize: 28,
                              color: Colors.white)),
                      const SizedBox(height: 4),
                      Text(
                          "${completed.length} tamamlanan işlem  •  ${completed.map((a) => a['customer_id']).toSet().length} farklı müşteri",
                          style: const TextStyle(
                              fontSize: 13, color: Colors.white))
                    ])),
          ],
          const SizedBox(height: 12),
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
                  hintText: 'Ad, hizmet veya tarih',
                  hintStyle:
                      const TextStyle(fontSize: 14, color: Color(0xff705962)))),
          const SizedBox(height: 8),
          Row(children: [
            for (final label in ['Aktif', 'Geçmiş', 'Tümü'])
              Expanded(
                  flex: label == 'Geçmiş' ? 6 : 5,
                  child: Semantics(
                      selected: filter == label,
                      child: TextButton(
                          style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 2, vertical: 8),
                              foregroundColor: filter == label
                                  ? salonWine
                                  : Theme.of(c).colorScheme.onSurfaceVariant),
                          onPressed: () => setState(() => filter = label),
                          child: Text(label,
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: filter == label
                                      ? FontWeight.w800
                                      : FontWeight.w500))))),
          ]),
          Row(children: [
            for (final label in ['Aktif', 'Geçmiş', 'Tümü'])
              Expanded(
                  flex: label == 'Geçmiş' ? 6 : 5,
                  child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      height: 2,
                      color: filter == label
                          ? salonWine
                          : Theme.of(c).colorScheme.outlineVariant))
          ]),
          const SizedBox(height: 8),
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
    final start = _turkeyTime(DateTime.parse(a['starts_at']));
    const months = [
      'Oca',
      'Şub',
      'Mar',
      'Nis',
      'May',
      'Haz',
      'Tem',
      'Ağu',
      'Eyl',
      'Eki',
      'Kas',
      'Ara'
    ];
    final reschedulable = customer &&
        !started &&
        a['can_reschedule'] != false &&
        actions.contains('cancelled');
    final reviewable =
        customer && a['status'] == 'completed' && a['rating'] == null;
    return Card(
        child: Padding(
            padding: const EdgeInsets.fromLTRB(15, 15, 15, 12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                    decoration: BoxDecoration(
                        color: salonRose,
                        borderRadius: BorderRadius.circular(14)),
                    padding:
                        const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
                    child: Column(children: [
                      Text(start.day.toString().padLeft(2, '0'),
                          style: const TextStyle(
                              fontFamily: 'Bodoni',
                              fontSize: 25,
                              fontWeight: FontWeight.w600,
                              height: 1.1,
                              color: salonWine)),
                      Text(months[start.month - 1],
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: salonWine)),
                      Text(start.year.toString(),
                          style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: salonWine)),
                    ])),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(a['business_name'],
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 3),
                      Text("${a['service_name']} • ${a['price']} TL",
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, color: salonWine)),
                      const SizedBox(height: 4),
                      Text(
                          "${displayDate(a['starts_at']).split(' ').last} – ${displayDate(a['ends_at']).split(' ').last} (TSİ)",
                          style: Theme.of(context).textTheme.bodySmall),
                    ])),
              ]),
              const SizedBox(height: 12),
              Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 8,
                  spacing: 10,
                  children: [
                    DecoratedBox(
                        decoration: BoxDecoration(
                            color: tone.withValues(alpha: .09),
                            borderRadius: BorderRadius.circular(14)),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            child: Text.rich(
                                TextSpan(children: [
                                  WidgetSpan(
                                      alignment: PlaceholderAlignment.middle,
                                      child:
                                          Icon(symbol, color: tone, size: 15)),
                                  TextSpan(
                                      text: "  ${states[a['status']] ?? ''}")
                                ]),
                                style: TextStyle(
                                    color: tone,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12)))),
                    Text("Uzman • ${a['staff_name']}",
                        style: Theme.of(context).textTheme.bodySmall),
                    if (!customer)
                      Text("Müşteri • ${a['customer_name']}",
                          style: Theme.of(context).textTheme.bodyMedium),
                  ]),
              if (a['rating'] != null)
                Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(children: [
                      const Icon(Icons.star_rounded,
                          color: Color(0xffA46821), size: 19),
                      const SizedBox(width: 4),
                      Expanded(
                          child: Text("${a['rating']}  ${a['comment'] ?? ''}"))
                    ])),
              if (actions.isNotEmpty || reviewable) ...[
                const Divider(height: 20),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  if (reschedulable)
                    OutlinedButton(
                        style: OutlinedButton.styleFrom(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 12)),
                        onPressed: () => move(a, refresh),
                        child: const Text('Tarihi değiştir')),
                  for (final key in actions)
                    FilledButton(
                        style: ['cancelled', 'rejected', 'no_show']
                                .contains(key)
                            ? FilledButton.styleFrom(
                                backgroundColor: salonRose,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                                foregroundColor: salonWine)
                            : null,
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
                  if (reviewable)
                    FilledButton(
                        onPressed: () => review(a, refresh),
                        child: const Text('Değerlendir'))
                ])
              ]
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
            const SalonHeading('Son bildirimler', Icons.notifications_outlined),
            if (unread > 0)
              Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('$unread okunmamış bildirim',
                      style: const TextStyle(
                          color: salonWine,
                          fontSize: 14,
                          fontWeight: FontWeight.w600))),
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
                color: n['is_read']
                    ? Colors.white
                    : Color.alphaBlend(
                        salonRose.withValues(alpha: .4), Colors.white),
                child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    leading: CircleAvatar(
                        radius: 18,
                        backgroundColor: n['is_read']
                            ? Theme.of(c).scaffoldBackgroundColor
                            : salonRose,
                        child: Icon(
                            n['is_read']
                                ? Icons.drafts_outlined
                                : Icons.mark_email_unread_outlined,
                            color: n['is_read'] ? null : salonWine,
                            size: 19,
                            semanticLabel:
                                n['is_read'] ? 'Okundu' : 'Okunmadı')),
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
