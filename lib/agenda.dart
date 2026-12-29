import 'customer.dart' show SalonRepository, salonSlotLabel;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef RowData = Map<String, dynamic>;
SupabaseClient get db => Supabase.instance.client;
String get uid => db.auth.currentUser!.id;
List<RowData> rows(dynamic value) => List<RowData>.from(value as List);

String displayDate(String timestamp) {
  final t = DateTime.parse(timestamp).toUtc().add(const Duration(hours: 3));
  String pad(int n) => n.toString().padLeft(2, '0');
  return '${pad(t.day)}.${pad(t.month)}.${t.year} • ${pad(t.hour)}:${pad(t.minute)}';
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
  late Future<List<RowData>> future = widget.load();
  Future<void> refresh() async {
    if (!mounted) return;
    setState(() {
      future = widget.load();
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
          return const Center(child: CircularProgressIndicator());
        if (s.hasError)
          return Center(
              child: TextButton.icon(
                  onPressed: refresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Yüklenemedi. Yeniden dene')));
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

class Agenda extends StatefulWidget {
  final bool owner;
  const Agenda({super.key, this.owner = false});
  @override
  State<Agenda> createState() => _AgendaState();
}

class _AgendaState extends State<Agenda> {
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
                  final times = await const SalonRepository().slots(
                      a['business_id'], a['service_id'], a['staff_id'], day);
                  return [
                    for (final t in times) {'time': t}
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
      load: () async => rows(await db.rpc('salon_appointments')),
      content: (c, list, refresh) {
        final visible = list.where((a) {
          final active = ['pending', 'confirmed'].contains(a['status']);
          return (filter == 'Tümü' || active == (filter == 'Aktif')) &&
              [
                a['business_name'],
                a['customer_name'],
                a['staff_name'],
                a['service_name'],
                displayDate(a['starts_at'])
              ].join(' ').toLowerCase().contains(query);
        }).toList()
          ..sort((a, b) =>
              DateTime.parse(a['starts_at'])
                  .compareTo(DateTime.parse(b['starts_at'])) *
              (filter == 'Aktif' ? 1 : -1));
        final completed = list.where(
            (a) => a['status'] == 'completed' && a['customer_id'] != uid);
        return [
          Text('Randevular', style: Theme.of(c).textTheme.headlineSmall),
          if (widget.owner)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                        '${completed.length} tamamlanan işlem • ${completed.fold<num>(0, (n, a) => n + (a['price'] as num))} TL hizmet bedeli\n${completed.map((a) => a['customer_id']).toSet().length} farklı müşteri'))),
          TextField(
              onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Ad, hizmet veya tarih ara')),
          Wrap(spacing: 8, children: [
            for (final label in ['Aktif', 'Geçmiş', 'Tümü'])
              ChoiceChip(
                  label: Text(label),
                  selected: filter == label,
                  onSelected: (_) => setState(() => filter = label))
          ]),
          if (visible.isEmpty)
            const Padding(
                padding: EdgeInsets.symmetric(vertical: 44),
                child: Center(child: Text('Bu seçimde randevu yok.'))),
          for (final a in visible) appointment(a, refresh)
        ];
      });
  Widget appointment(RowData a, Future<void> Function() refresh) {
    final customer = a['customer_id'] == uid;
    final started = !DateTime.parse(a['starts_at']).isAfter(DateTime.now());
    final actions = availableActions(a['status'], customer, started);
    const labels = {
      'confirmed': 'Kabul et',
      'cancelled': 'İptal et',
      'rejected': 'Reddet',
      'completed': 'Tamamla',
      'no_show': 'Gelmedi'
    };
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(states[a['status']] ?? '',
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.bold)),
              Text(a['business_name'],
                  style: Theme.of(context).textTheme.titleMedium),
              Text(
                  '${displayDate(a['starts_at'])} – ${displayDate(a['ends_at']).split(' ').last} (TSİ)'),
              Text("${a['service_name']} • ${a['price']} TL"),
              Text("Uzman: ${a['staff_name']}"),
              if (!customer) Text("Müşteri: ${a['customer_name']}"),
              if (a['rating'] != null)
                Text("★ ${a['rating']}  ${a['comment'] ?? ''}"),
              Wrap(children: [
                if (customer && !started && actions.contains('cancelled'))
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

class Notices extends StatelessWidget {
  const Notices({super.key});
  @override
  Widget build(BuildContext context) => DataList(
      load: () async => await db
          .from('salon_notifications')
          .select()
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(100),
      content: (c, list, refresh) => [
            if (list.isEmpty) const Text('Henüz bildirim yok.'),
            for (final n in list)
              ListTile(
                  leading: Icon(n['is_read']
                      ? Icons.drafts_outlined
                      : Icons.mark_email_unread_outlined),
                  title: Text(n['body']),
                  subtitle: Text(displayDate(n['created_at'])),
                  onTap: n['is_read']
                      ? null
                      : () => perform(
                          c,
                          () => db
                              .from('salon_notifications')
                              .update({'is_read': true}).eq('id', n['id']),
                          refresh))
          ]);
}
