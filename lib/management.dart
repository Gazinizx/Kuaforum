import 'salon_hours.dart';
import 'salon_theme.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef _Row = Map<String, dynamic>;
typedef _Schedule = ({
  List<_Row> salons,
  _Row salon,
  List<_Row> services,
  Map<int, _Row> hours,
  List<_Row> leave,
  Map<String, String> team,
});

const _days = [
  'Pazartesi',
  'Salı',
  'Çarşamba',
  'Perşembe',
  'Cuma',
  'Cumartesi',
  'Pazar',
];
const _istanbulOffset = Duration(hours: 3);

String _two(int value) => value.toString().padLeft(2, '0');
String _clock(int minutes) => '${_two(minutes ~/ 60)}:${_two(minutes % 60)}';
String _date(DateTime d) => '${_two(d.day)}.${_two(d.month)}.${d.year}';
String _stamp(String iso) {
  final d = DateTime.parse(iso).toUtc().add(_istanbulOffset);
  return '${_date(d)} ${_clock(d.hour * 60 + d.minute)}';
}

/// A fine fan of curves behind the salon name, independent of text scale.
class _SilkLines extends CustomPainter {
  const _SilkLines();

  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint()
      ..color = const Color(0x33FFDEC0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    for (int step = 0; step < 16; step++) {
      final t = step / 15;
      final path = Path()
        ..moveTo(size.width * (.38 + .4 * t), size.height)
        ..cubicTo(
            size.width * .93,
            size.height * (.9 - .5 * t),
            size.width * (.55 + .41 * t),
            size.height * (.21 + .33 * t),
            size.width,
            size.height * (.01 + .33 * t));
      canvas.drawPath(path, brush);
    }
  }

  @override
  bool shouldRepaint(_SilkLines oldDelegate) => false;
}

class SalonPanel extends StatelessWidget {
  const SalonPanel({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF351721), salonWine]),
          borderRadius: BorderRadius.circular(24),
        ),
        child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: CustomPaint(
                painter: const _SilkLines(),
                child:
                    Padding(padding: const EdgeInsets.all(20), child: child))),
      );
}

class _SectionMark extends StatelessWidget {
  const _SectionMark(this.icon);
  final IconData icon;
  @override
  Widget build(BuildContext context) => DecoratedBox(
      decoration: BoxDecoration(
          color: salonRose, borderRadius: BorderRadius.circular(13)),
      child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(icon, size: 20, color: salonWine)));
}

class _Section extends StatelessWidget {
  const _Section(
      {required super.key,
      required this.icon,
      required this.title,
      this.subtitle,
      this.initiallyExpanded = false,
      required this.children});
  final IconData icon;
  final Widget title;
  final Widget? subtitle;
  final bool initiallyExpanded;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
          key: key,
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          initiallyExpanded: initiallyExpanded,
          shape: const Border(),
          collapsedShape: const Border(),
          leading: _SectionMark(icon),
          title: title,
          subtitle: subtitle,
          children: [
            const Divider(height: 1, indent: 16, endIndent: 16),
            ...children,
            const SizedBox(height: 8),
          ]));
}

class _EditorTitle extends StatelessWidget {
  const _EditorTitle(this.icon, this.title);
  final IconData icon;
  final String title;
  @override
  Widget build(BuildContext context) => Row(children: [
        _SectionMark(icon),
        const SizedBox(width: 12),
        Expanded(
            child: Text(title,
                style: const TextStyle(
                    color: salonInk,
                    fontFamily: 'Bodoni',
                    fontSize: 23,
                    fontWeight: FontWeight.w600,
                    height: 1.15)))
      ]);
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
      decoration: BoxDecoration(
          color: salonRose.withValues(alpha: .49),
          borderRadius: BorderRadius.circular(14)),
      padding: const EdgeInsets.all(12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.info_outline_rounded, size: 17, color: salonWine),
        const SizedBox(width: 9),
        Expanded(
            child: Text(text,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(height: 1.5, color: salonInk)))
      ]));
}

class SalonManagement extends StatefulWidget {
  const SalonManagement({super.key, this.employee = false});
  final bool employee;
  @override
  State<SalonManagement> createState() => _SalonManagementState();
}

class _SalonManagementState extends State<SalonManagement> {
  final db = Supabase.instance.client;
  String get uid => db.auth.currentUser!.id;
  String? selected;
  late Future<_Schedule?> schedule = load();
  bool saving = false;

  Future<_Schedule?> load() async {
    final query = db
        .from('businesses')
        .select('id,name,address,is_temporarily_closed')
        .eq('status', 'active');
    final List<_Row> salons;
    if (widget.employee) {
      final jobs = await db
          .from('employees')
          .select('business_id')
          .eq('user_id', uid)
          .eq('is_active', true);
      if (jobs.isEmpty) return null;
      salons = await query
          .inFilter('id', jobs.map((e) => e['business_id'] as String).toList())
          .order('name');
    } else {
      salons = await query.eq('owner_id', uid).order('name');
    }
    if (salons.isEmpty) return null;
    final salon = salons.firstWhere(
      (e) => e['id'] == selected,
      orElse: () => salons.first,
    );
    final id = salon['id'] as String;
    final (services, hours, leave, staff) = await (
      db
          .from('services')
          .select(salonServiceColumns)
          .eq('business_id', id)
          .order('name'),
      db.from('business_hours').select(salonHoursColumns).eq('business_id', id),
      db
          .from('employee_time_off')
          .select(
              'id,starts_at,ends_at,status,employees!inner(user_id,business_id,is_active)')
          .eq('employees.business_id', id)
          .eq('employees.is_active', true)
          .gt('ends_at', DateTime.now().toUtc().toIso8601String())
          .order('starts_at'),
      db.rpc<List>('salon_staff', params: {'p_business_id': id}),
    ).wait;
    return (
      salons: salons,
      salon: salon,
      services: services,
      hours: {for (final h in salonHours(hours)) h['weekday'] as int: h},
      leave: [
        for (final l in leave)
          if (!widget.employee || l['employees']['user_id'] == uid)
            {...l, 'staff_id': l['employees']['user_id']}
      ],
      team: {
        for (final row in staff)
          row['id'] as String: (row['name'] as String?) ?? 'Ekip üyesi',
      },
    );
  }

  Future<void> refresh() async {
    setState(() {
      schedule = load();
    });
    try {
      await schedule;
    } catch (_) {
      /* FutureBuilder displays retry. */
    }
  }

  Future<void> save(Future<dynamic> Function() write) async {
    if (!mounted || saving) return;
    setState(() => saving = true);
    try {
      await write();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Değişiklik kaydedildi.')));
      await refresh();
    } catch (error) {
      if (!mounted) return;
      final conflict = error is PostgrestException &&
          (error.code == '23P01' ||
              error.message.toLowerCase().contains('randevu'));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is PostgrestException && error.code == 'P0102'
                ? 'Çalışanın bekleyen veya onaylı randevuları var. Önce bu randevuları sonuçlandırın.'
                : conflict
                    ? 'Bu aralıkta bir randevu veya izin var. Farklı bir zaman seçin.'
                    : 'Kaydedilemedi. Bilgileri ve bağlantınızı kontrol edin.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<bool> confirm(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: _EditorTitle(Icons.help_outline_rounded, title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Onayla'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> closure(String id, bool closed) async {
    if (await confirm(
      closed ? 'Yeni randevular durdurulsun mu?' : 'Salon tekrar açılsın mı?',
      closed
          ? 'Mevcut randevular iptal edilmez.'
          : 'Çalışma saatlerinde yeni randevular alınabilir.',
    )) {
      await save(
        () => db.rpc(
          'set_business_temporarily_closed',
          params: {'p_business_id': id, 'p_closed': closed},
        ),
      );
    }
  }

  Future<void> editDetails(_Row salon) async {
    final data = await showDialog<_Row>(
        context: context,
        builder: (_) => SalonDetailsEditor(
            name: salon['name'], address: salon['address'] ?? ''));
    if (data != null)
      await save(() => db.rpc('update_my_business_profile', params: {
            'p_business_id': salon['id'],
            'p_name': data['name'],
            'p_address': data['address']
          }));
  }

  Future<void> editService(String id, Map<String, String> team,
      [_Row? old]) async {
    final data = await showDialog<_Row>(
      context: context,
      builder: (_) => SalonServiceEditor(service: old, team: team),
    );
    if (data == null) return;
    data['duration_minutes'] = data.remove('minutes');
    data['is_active'] = data.remove('active');
    if (old == null) {
      await save(
        () => db
            .from('services')
            .insert({'business_id': id, ...data})
            .select('id')
            .single(),
      );
    } else {
      await save(
        () => db
            .from('services')
            .update(data)
            .eq('id', old['id'])
            .select('id')
            .single(),
      );
    }
  }

  Future<void> editHours(String id, int day, _Row? old) async {
    final hours = await showDialog<_Row>(
      context: context,
      builder: (_) => SalonHoursEditor(day: day, previous: old),
    );
    if (hours == null) return;
    if (hours.isEmpty) {
      // Keep both time columns intact on a closed day.
      await save(() => db
          .from('business_hours')
          .update({'is_closed': true})
          .eq('business_id', id)
          .eq('weekday', day % 7)
          .select('weekday')
          .single());
      return;
    }
    final days = hours['days'] as List<int>? ?? [day];
    await save(() => db.from('business_hours').upsert([
          for (final weekday in days)
            {
              'business_id': id,
              'weekday': weekday % 7,
              'is_closed': false,
              'opens_at': _clock(hours['opens']),
              'closes_at': _clock(hours['closes']),
            }
        ], onConflict: 'business_id,weekday'));
  }

  Future<void> addLeave(_Schedule data) async {
    final leave = await showDialog<_Row>(
      context: context,
      builder: (_) => SalonLeaveEditor(
        employee: widget.employee,
        staff: widget.employee ? {uid: data.team[uid] ?? 'Ben'} : data.team,
      ),
    );
    if (leave == null || !mounted) return;
    await save(() => db.rpc('salon_add_leave', params: {
          'p_business_id': data.salon['id'],
          'p_staff_id': leave['staff_id'],
          'p_start': leave['starts_at'],
          'p_end': leave['ends_at']
        }));
  }

  Future<void> reviewLeave(_Row leave, bool approve) async {
    if (await confirm(
        approve
            ? 'İzin onaylansın mı?'
            : leave['status'] == 'approved'
                ? 'İzin kaldırılsın mı?'
                : 'İzin reddedilsin mi?',
        '${_stamp(leave['starts_at'])} – ${_stamp(leave['ends_at'])}')) {
      await save(() => db
          .from('employee_time_off')
          .update(
              {'status': approve ? 'approved' : 'rejected', 'reviewed_by': uid})
          .eq('id', leave['id'])
          .eq('status', leave['status'])
          .select('id')
          .single());
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_Schedule?>(
        future: schedule,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done)
            return const Center(child: CircularProgressIndicator());
          final data = snapshot.data;
          if (data == null) {
            return Center(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      SalonEmpty(
                          snapshot.hasError
                              ? 'Salon bilgileri alınamadı.'
                              : widget.employee
                                  ? 'Etkin bir salon bağlantınız yok.'
                                  : 'Yönetim için onaylanmış bir salon gerekiyor.',
                          snapshot.hasError
                              ? Icons.cloud_off_outlined
                              : Icons.storefront_outlined),
                      OutlinedButton.icon(
                          onPressed: refresh,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Yenile')),
                    ])));
          }
          final id = data.salon['id'] as String;
          final closed = data.salon['is_temporarily_closed'] == true;
          return Stack(
            children: [
              AbsorbPointer(
                absorbing: saving,
                child: RefreshIndicator(
                  onRefresh: refresh,
                  child: ListView(
                    key: PageStorageKey('management-$id'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
                    children: [
                      if (data.salons.length > 1)
                        Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: DropdownButtonFormField<String>(
                              decoration: const InputDecoration(
                                  labelText: 'Salon seç',
                                  prefixIcon: Icon(Icons.storefront_outlined)),
                              key: ValueKey(id),
                              isExpanded: true,
                              initialValue: id,
                              items: [
                                for (final s in data.salons)
                                  DropdownMenuItem(
                                      value: s['id'] as String,
                                      child: Text(s['name'],
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis)),
                              ],
                              onChanged: (v) {
                                selected = v;
                                refresh();
                              },
                            )),
                      SalonPanel(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Row(children: [
                              Expanded(
                                  child: Text(
                                      widget.employee
                                          ? 'ÇALIŞTIĞIM SALON'
                                          : 'SALON YÖNETİMİ',
                                      style: const TextStyle(
                                          color: Color(0xFFF7D9C6),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 1.5))),
                              if (!widget.employee)
                                IconButton(
                                    tooltip: 'Salon bilgilerini düzenle',
                                    style: IconButton.styleFrom(
                                        backgroundColor: Colors.white12,
                                        foregroundColor: Colors.white),
                                    icon: const Icon(Icons.edit_outlined,
                                        size: 19),
                                    onPressed: () => editDetails(data.salon)),
                            ]),
                            const SizedBox(height: 6),
                            Text(data.salon['name'],
                                style: const TextStyle(
                                    fontFamily: 'Bodoni',
                                    color: Colors.white,
                                    fontSize: 30,
                                    fontWeight: FontWeight.w600,
                                    height: 1.16)),
                            const SizedBox(height: 10),
                            Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(Icons.place_outlined,
                                      color: Color(0xFFF9E4E7), size: 17),
                                  const SizedBox(width: 5),
                                  Expanded(
                                      child: Text(
                                          data.salon['address'] ??
                                              'Adres belirtilmedi',
                                          style: const TextStyle(
                                              color: Color(0xFFFFF4EF),
                                              height: 1.35,
                                              fontSize: 13))),
                                ])
                          ])),
                      const SizedBox(height: 10),
                      if (!widget.employee)
                        Card(
                          child: SwitchListTile(
                            value: closed,
                            onChanged: (v) => closure(id, v),
                            title: const Text('Geçici olarak kapalı'),
                            subtitle: Text(
                              closed
                                  ? 'Yeni randevu alımı durduruldu.'
                                  : 'Müsait saatler müşterilere açık.',
                            ),
                          ),
                        ),
                      if (!widget.employee &&
                          (!data.services.any((s) => s['active'] == true) ||
                              data.hours.isEmpty))
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: _Note(
                            'Randevu alabilmek için en az bir hizmeti etkinleştirin ve çalışma saatlerinizi girin.',
                          ),
                        ),
                      _Section(
                        initiallyExpanded: !widget.employee,
                        key: const PageStorageKey('content_cut'),
                        icon: Icons.content_cut,
                        title: const Text('Hizmetler'),
                        subtitle: Text(
                            '${data.services.where((s) => s['active'] == true).length} etkin hizmet'),
                        children: [
                          if (!widget.employee)
                            TextButton.icon(
                              onPressed: () => editService(id, data.team),
                              icon: const Icon(Icons.add),
                              label: const Text('Hizmet ekle'),
                            ),
                          if (data.services.isEmpty)
                            const SalonEmpty('Henüz hizmet yok.',
                                Icons.content_cut_outlined),
                          for (final service in data.services)
                            ListTile(
                              title: Text(service['name'],
                                  style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: service['active'] == true
                                          ? salonInk
                                          : Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant)),
                              leading: Icon(
                                  service['active'] == true
                                      ? Icons.check_circle_outline_rounded
                                      : Icons.pause_circle_outline,
                                  color: service['active'] == true
                                      ? const Color(0xFF27644E)
                                      : salonWine,
                                  size: 19),
                              subtitle: Text(
                                '${service['minutes']} dk • ${(service['price'] as num).toStringAsFixed(2).replaceAll('.', ',')} ₺${service['active'] == true ? '' : ' • Pasif'}',
                              ),
                              trailing: widget.employee
                                  ? null
                                  : const Icon(Icons.edit_outlined),
                              onTap: widget.employee
                                  ? null
                                  : () => editService(id, data.team, service),
                            ),
                        ],
                      ),
                      _Section(
                        key: const PageStorageKey('schedule'),
                        icon: Icons.schedule,
                        title: const Text('Çalışma saatleri'),
                        subtitle: Text(
                            '${data.hours.length} gün açık • Türkiye saati'),
                        children: [
                          for (int day = 1; day <= 7; day++)
                            ListTile(
                              title: Text(_days[day - 1]),
                              leading: Icon(
                                  data.hours[day] == null
                                      ? Icons.do_disturb_alt_outlined
                                      : Icons.schedule_outlined,
                                  color: data.hours[day] == null
                                      ? Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant
                                      : salonWine,
                                  size: 19),
                              subtitle: Text(
                                data.hours[day] == null
                                    ? 'Kapalı'
                                    : '${_clock(data.hours[day]!['opens'])} – ${_clock(data.hours[day]!['closes'])}',
                              ),
                              trailing: widget.employee
                                  ? null
                                  : const Icon(Icons.edit_outlined),
                              onTap: widget.employee
                                  ? null
                                  : () => editHours(id, day, data.hours[day]),
                            ),
                        ],
                      ),
                      _Section(
                        initiallyExpanded: widget.employee,
                        key: const PageStorageKey('event_busy'),
                        icon: Icons.event_busy,
                        title: Text(
                          widget.employee ? 'İzinlerim' : 'İzin ve mola',
                        ),
                        subtitle: data.leave
                                .any((l) => l['status'] == 'pending')
                            ? Text(
                                '${data.leave.where((l) => l['status'] == 'pending').length} talep onay bekliyor')
                            : null,
                        children: [
                          TextButton.icon(
                            onPressed:
                                data.team.isEmpty ? null : () => addLeave(data),
                            icon: const Icon(Icons.add),
                            label: Text(widget.employee
                                ? 'İzin talep et'
                                : 'İzin ekle'),
                          ),
                          if (data.leave.isEmpty)
                            const SalonEmpty('Planlanmış izin yok.',
                                Icons.event_available_outlined),
                          for (final leave in data.leave)
                            ListTile(
                              title: Text(
                                data.team[leave['staff_id']] ?? 'Ekip üyesi',
                              ),
                              subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: 4),
                                    Text(
                                        '${_stamp(leave['starts_at'])} – ${_stamp(leave['ends_at'])}'),
                                    Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text(
                                            switch (leave['status']) {
                                              'approved' => 'Onaylandı',
                                              'pending' => 'Onay bekliyor',
                                              _ => 'Reddedildi'
                                            },
                                            style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                color: switch (
                                                    leave['status']) {
                                                  'approved' =>
                                                    const Color(0xFF27644E),
                                                  'pending' =>
                                                    const Color(0xFF895113),
                                                  _ => salonWine
                                                }))),
                                    if (!widget.employee &&
                                        leave['status'] != 'rejected')
                                      Wrap(children: [
                                        if (leave['status'] == 'pending')
                                          TextButton(
                                              onPressed: () =>
                                                  reviewLeave(leave, true),
                                              child: const Text('Onayla')),
                                        TextButton(
                                            onPressed: () =>
                                                reviewLeave(leave, false),
                                            child: Text(
                                                leave['status'] == 'pending'
                                                    ? 'Reddet'
                                                    : 'İzni kaldır')),
                                      ]),
                                  ]),
                            ),
                        ],
                      ),
                      _Section(
                        key: const PageStorageKey('people_outline'),
                        icon: Icons.people_outline,
                        title: const Text('Salon ekibi'),
                        subtitle: Text('${data.team.length} uzman'),
                        children: [
                          if (data.team.isEmpty)
                            const SalonEmpty(
                                'Henüz uzman eklenmedi.', Icons.people_outline),
                          for (final entry in data.team.entries)
                            SalonMemberTile(
                                name: entry.value,
                                isCurrentUser: entry.key == uid,
                                onRemove: widget.employee
                                    ? null
                                    : () => save(() =>
                                        db.rpc('salon_remove_staff', params: {
                                          'p_business_id': id,
                                          'p_staff_id': entry.key,
                                        }))),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (saving) const LinearProgressIndicator(),
            ],
          );
        },
      );
}

class SalonServiceEditor extends StatefulWidget {
  const SalonServiceEditor({super.key, this.service, this.team = const {}});
  final Map<String, String> team;
  final _Row? service;
  @override
  State<SalonServiceEditor> createState() => _SalonServiceEditorState();
}

class _SalonServiceEditorState extends State<SalonServiceEditor> {
  final form = GlobalKey<FormState>();
  late bool everyone = widget.service?['staff_ids'] == null;
  late final chosen = Set<String>.from(widget.service?['staff_ids'] ?? [])
      .intersection(widget.team.keys.toSet());
  late bool active = widget.service?['active'] ?? true;
  final result = <String, dynamic>{};
  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        title: _EditorTitle(Icons.content_cut_rounded,
            widget.service == null ? 'Yeni hizmet' : 'Hizmeti düzenle'),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: widget.service?['name'],
                maxLength: 100,
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.content_cut, size: 19),
                    labelText: 'Hizmet adı'),
                validator: (v) =>
                    v!.trim().isEmpty ? 'Hizmet adı girin.' : null,
                onSaved: (v) => result['name'] = v!.trim(),
              ),
              TextFormField(
                initialValue: widget.service?['price']?.toString().replaceAll(
                      '.',
                      ',',
                    ),
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.payments_outlined, size: 19),
                    labelText: 'Fiyat (₺)'),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                validator: (v) =>
                    RegExp(r'^\d{1,8}([.,]\d{1,2})?$').hasMatch(v!.trim())
                        ? null
                        : 'Örnek fiyat 250,50',
                onSaved: (v) =>
                    result['price'] = num.parse(v!.trim().replaceAll(',', '.')),
              ),
              const SizedBox(height: 14),
              TextFormField(
                initialValue: widget.service?['minutes']?.toString(),
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.timer_outlined, size: 19),
                    labelText: 'Süre (dakika)'),
                keyboardType: TextInputType.number,
                validator: (v) {
                  final minutes = int.tryParse(v!.trim(), radix: 10) ?? 0;
                  return minutes >= 5 && minutes <= 480
                      ? null
                      : '5–480 dakika girin.';
                },
                onSaved: (v) => result['minutes'] = int.parse(v!.trim()),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Randevuya açık'),
                value: active,
                onChanged: (v) => setState(() => active = v),
              ),
              if (widget.team.isNotEmpty) ...[
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Tüm uzmanlar'),
                    value: everyone,
                    onChanged: (v) => setState(() => everyone = v)),
                if (!everyone) ...[
                  const Text('Bu hizmeti veren uzmanları seçin.'),
                  Wrap(spacing: 6, children: [
                    for (final staff in widget.team.entries)
                      FilterChip(
                          label: Text(staff.value),
                          selected: chosen.contains(staff.key),
                          onSelected: (v) => setState(() {
                                if (v) {
                                  chosen.add(staff.key);
                                } else {
                                  chosen.remove(staff.key);
                                }
                              }))
                  ])
                ]
              ],
            ],
          ),
        ),
        actions: [
          _cancel(context),
          FilledButton(
            onPressed: !everyone && chosen.isEmpty
                ? null
                : () {
                    if (!form.currentState!.validate()) return;
                    form.currentState!.save();
                    Navigator.pop(context, {
                      ...result,
                      'active': active,
                      if (widget.team.isNotEmpty)
                        'staff_ids': everyone ? null : chosen.toList()
                    });
                  },
            child: const Text('Kaydet'),
          ),
        ],
      );
}

Widget _cancel(BuildContext context) => TextButton(
      onPressed: () => Navigator.pop(context),
      child: const Text('Vazgeç'),
    );

int? _parseHours(String raw, {bool midnight = false}) {
  final value = raw.trim();
  if (midnight && value == '24:00') return 1440;
  if (!RegExp(r'^([01]?\d|2[0-3]):[0-5]\d$').hasMatch(value)) return null;
  final parts = value.split(':');
  return int.parse(parts.first) * 60 + int.parse(parts.last);
}

class SalonHoursEditor extends StatefulWidget {
  const SalonHoursEditor({super.key, required this.day, this.previous});
  final int day;
  final _Row? previous;
  @override
  State<SalonHoursEditor> createState() => _SalonHoursEditorState();
}

class _SalonHoursEditorState extends State<SalonHoursEditor> {
  final form = GlobalKey<FormState>();
  final extraDays = <int>{};
  late String opens = _clock(widget.previous?['opens'] ?? 540);
  late String closes = _clock(widget.previous?['closes'] ?? 1080);
  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        title: _EditorTitle(Icons.schedule_rounded, _days[widget.day - 1]),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: opens,
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.wb_sunny_outlined, size: 19),
                    labelText: 'Açılış'),
                onChanged: (v) => opens = v,
                validator: (v) =>
                    _parseHours(v!) == null ? 'Örnek saat 09:00' : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                initialValue: closes,
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.dark_mode_outlined, size: 19),
                    labelText: 'Kapanış'),
                onChanged: (v) => closes = v,
                validator: (v) {
                  final end = _parseHours(v!, midnight: true);
                  if (end == null) return 'Örnek saat 18:00';
                  return end <= (_parseHours(opens) ?? -1)
                      ? 'Açılıştan sonra olmalı.'
                      : null;
                },
              ),
              const SizedBox(height: 12),
              ExpansionTile(
                initiallyExpanded: false,
                tilePadding: EdgeInsets.zero,
                title: const Text('Diğer günlere uygula'),
                subtitle: extraDays.isEmpty
                    ? null
                    : Text('${extraDays.length + 1} gün seçildi'),
                children: [
                  const Text(
                      'Seçtiğin diğer günler de bu saatlerde açık olacak.'),
                  Wrap(spacing: 6, children: [
                    for (var day = 1; day <= 7; day++)
                      if (day != widget.day)
                        FilterChip(
                          label: Text(_days[day - 1]),
                          selected: extraDays.contains(day),
                          onSelected: (selected) => setState(() {
                            if (selected) {
                              extraDays.add(day);
                            } else {
                              extraDays.remove(day);
                            }
                          }),
                        )
                  ]),
                ],
              ),
              const SizedBox(height: 8),
              const _Note('Mevcut randevular bu değişiklikten etkilenmez.'),
            ],
          ),
        ),
        actions: [
          if (widget.previous != null && extraDays.isEmpty)
            TextButton(
              onPressed: () => Navigator.pop(context, <String, dynamic>{}),
              child: const Text('Kapalı yap'),
            ),
          _cancel(context),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate())
                Navigator.pop(context, <String, dynamic>{
                  'opens': _parseHours(opens),
                  'closes': _parseHours(closes, midnight: true),
                  if (extraDays.isNotEmpty)
                    'days': [widget.day, ...extraDays]..sort(),
                });
            },
            child: const Text('Kaydet'),
          ),
        ],
      );
}

class SalonLeaveEditor extends StatefulWidget {
  const SalonLeaveEditor(
      {super.key, required this.staff, this.employee = false});
  final bool employee;
  final Map<String, String> staff;
  @override
  State<SalonLeaveEditor> createState() => _SalonLeaveEditorState();
}

class _SalonLeaveEditorState extends State<SalonLeaveEditor> {
  late String staff = widget.staff.keys.first;
  DateTime get today {
    final now = DateTime.now().toUtc().add(_istanbulOffset);
    return DateTime(now.year, now.month, now.day);
  }

  late DateTime start = widget.employee
      ? DateTime(today.year, today.month, today.day + 1)
      : today;
  late DateTime end = start;
  String opens = '09:00', closes = '18:00';
  bool allDay = false;
  String? error;

  Future<void> chooseDate(bool first) async {
    final selected = await showDatePicker(
      context: context,
      firstDate: first ? today : start,
      initialDate: first ? start : end,
      lastDate: DateTime(today.year + 2, today.month, today.day),
      helpText: first ? 'Başlangıç tarihi' : 'Bitiş tarihi',
      cancelText: 'Vazgeç',
      confirmText: 'Seç',
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (first) {
        start = selected;
        if (start.isAfter(end)) end = start;
      } else {
        end = selected;
      }
      error = null;
    });
  }

  DateTime utcTime(DateTime day, int minutes) => DateTime.utc(
        day.year,
        day.month,
        day.day,
      ).add(Duration(minutes: minutes)).subtract(_istanbulOffset);

  void submit() {
    final from = allDay ? 0 : _parseHours(opens);
    final to = allDay ? 1440 : _parseHours(closes, midnight: true);
    if (from == null || to == null) {
      setState(() => error = 'Saatleri 09:00 biçiminde girin.');
      return;
    }
    final a = utcTime(start, from), b = utcTime(end, to);
    if (!b.isAfter(a)) {
      setState(() => error = 'Bitiş, başlangıçtan sonra olmalı.');
      return;
    }
    if (widget.employee && !a.isAfter(DateTime.now().toUtc())) {
      setState(
          () => error = 'İzin talebi için ileri bir başlangıç saati seçin.');
      return;
    }
    if (!b.isAfter(DateTime.now().toUtc())) {
      setState(() => error = 'Bitiş zamanı geçmişte olamaz.');
      return;
    }
    Navigator.pop(context, <String, dynamic>{
      'staff_id': staff,
      'starts_at': a.toIso8601String(),
      'ends_at': b.toIso8601String(),
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        title: const _EditorTitle(Icons.event_busy_rounded, 'İzin veya mola'),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InputDecorator(
                  decoration: const InputDecoration(
                      labelText: 'Uzman',
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 14, vertical: 6)),
                  child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                    value: staff,
                    isExpanded: true,
                    items: [
                      for (final entry in widget.staff.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value,
                              overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => staff = v);
                    },
                  ))),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: allDay,
                title: const Text('Tüm gün'),
                onChanged: (v) => setState(() {
                  allDay = v;
                  error = null;
                }),
              ),
              TextButton.icon(
                icon: const Icon(Icons.calendar_today_outlined, size: 17),
                onPressed: () => chooseDate(true),
                label: Text('Başlangıç · ${_date(start)}'),
              ),
              if (!allDay)
                TextFormField(
                  initialValue: opens,
                  onChanged: (v) => opens = v,
                  decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.schedule, size: 19),
                      labelText: 'Başlangıç saati'),
                ),
              TextButton.icon(
                icon: const Icon(Icons.calendar_today_outlined, size: 17),
                onPressed: () => chooseDate(false),
                label: Text('Bitiş · ${_date(end)}'),
              ),
              if (!allDay)
                TextFormField(
                  initialValue: closes,
                  onChanged: (v) => closes = v,
                  decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.schedule, size: 19),
                      labelText: 'Bitiş saati'),
                ),
              const SizedBox(height: 8),
              const _Note(
                'Tarihler ve saatler Türkiye saatine göredir.',
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
        actions: [
          _cancel(context),
          FilledButton(onPressed: submit, child: const Text('Kaydet')),
        ],
      );
}

class SalonDetailsEditor extends StatefulWidget {
  const SalonDetailsEditor(
      {super.key,
      required this.name,
      required this.address,
      this.application = false});
  final bool application;
  final String name;
  final String address;

  @override
  State<SalonDetailsEditor> createState() => _SalonDetailsEditorState();
}

class _SalonDetailsEditorState extends State<SalonDetailsEditor> {
  final form = GlobalKey<FormState>();
  final result = <String, dynamic>{};
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        title: _EditorTitle(Icons.storefront_outlined,
            widget.application ? 'Salon başvurusu' : 'Salon bilgileri'),
        content: Form(
            key: form,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                  initialValue: widget.name,
                  maxLength: 80,
                  decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.storefront_outlined, size: 19),
                      labelText: 'Salon adı'),
                  validator: (v) =>
                      v!.trim().length < 2 ? 'En az 2 karakter girin.' : null,
                  onSaved: (v) => result['name'] = v!.trim()),
              TextFormField(
                  initialValue: widget.address,
                  maxLength: 180,
                  maxLines: 3,
                  decoration: const InputDecoration(
                      labelText: 'Adres', hintText: 'İl, ilçe ve açık adres'),
                  validator: (v) =>
                      v!.trim().length < 5 ? 'En az 5 karakter girin.' : null,
                  onSaved: (v) => result['address'] = v!.trim()),
            ])),
        actions: [
          _cancel(context),
          FilledButton(
              onPressed: () {
                if (!form.currentState!.validate()) return;
                form.currentState!.save();
                Navigator.pop(context, result);
              },
              child: Text(widget.application ? 'Başvuruyu gönder' : 'Kaydet'))
        ]);
  }
}

class SalonMemberTile extends StatelessWidget {
  const SalonMemberTile(
      {super.key,
      required this.name,
      required this.isCurrentUser,
      this.onRemove});
  final String name;
  final bool isCurrentUser;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => ListTile(
      leading: CircleAvatar(
          backgroundColor: salonRose,
          foregroundColor: salonWine,
          child: Text(
              name.trim().isEmpty
                  ? '•'
                  : name.trim().characters.first.toUpperCase(),
              style: const TextStyle(
                  fontFamily: 'Bodoni',
                  fontSize: 20,
                  fontWeight: FontWeight.w600))),
      title: Text(name),
      subtitle: isCurrentUser ? const Text('Siz') : null,
      trailing: isCurrentUser || onRemove == null
          ? null
          : IconButton(
              tooltip: 'Ekipten çıkar',
              icon: const Icon(Icons.person_remove_outlined),
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                            scrollable: true,
                            title: _EditorTitle(Icons.person_remove_outlined,
                                '$name ekipten çıkarılsın mı?'),
                            content: const Text(
                                'Çalışan bu salonda yeni randevu alamaz. Geçmiş randevular korunur. Diğer çalışanlara gönderilen davetler geçerli kalır.'),
                            actions: [
                              _cancel(ctx),
                              FilledButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('Ekipten çıkar')),
                            ]));
                if (context.mounted && confirmed == true) onRemove!();
              }));
}
