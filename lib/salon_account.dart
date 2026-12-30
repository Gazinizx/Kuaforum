import 'salon_reports.dart';
import 'management.dart' show SalonDetailsEditor;
import 'salon_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'agenda.dart';
import 'customer.dart';

Future<void> openSection(BuildContext c, String title, Widget body) =>
    Navigator.push(
        c,
        MaterialPageRoute<void>(
            builder: (_) => Theme(
                data: salonTheme(),
                child:
                    Scaffold(appBar: AppBar(title: Text(title)), body: body))));

Future<String?> ask(BuildContext context, String label,
    {String initial = '',
    int max = 80,
    int min = 2,
    bool invitation = false}) async {
  String text = initial;
  return showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
          builder: (c, change) => AlertDialog(
                  icon: Icon(invitation
                      ? Icons.key_rounded
                      : max == 500
                          ? Icons.flag_outlined
                          : Icons.person_outline_rounded),
                  title: Text(label),
                  content: SingleChildScrollView(
                      child: TextFormField(
                          autofocus: true,
                          decoration: InputDecoration(
                            hintText: invitation
                                ? '10 karakterli kod'
                                : max == 500
                                    ? 'Bize biraz anlat…'
                                    : 'Ad ve soyad',
                          ),
                          style: invitation
                              ? const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 2,
                                  color: salonWine)
                              : null,
                          minLines: max == 500 ? 3 : 1,
                          initialValue: initial,
                          maxLength: max,
                          maxLines: invitation ? 1 : null,
                          autocorrect: !invitation,
                          enableSuggestions: !invitation,
                          textCapitalization: invitation
                              ? TextCapitalization.characters
                              : TextCapitalization.sentences,
                          inputFormatters: invitation
                              ? [
                                  FilteringTextInputFormatter.deny(
                                      RegExp(r'\s'))
                                ]
                              : null,
                          onChanged: (v) => change(() => text = v.trim()))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Vazgeç')),
                    FilledButton(
                        onPressed: text.length < min
                            ? null
                            : () => Navigator.pop(c, text),
                        child: const Text('Devam'))
                  ])));
}

Future<void> reportPost(BuildContext c, String id) async {
  final reason = await ask(c, 'Bildiriminin nedeni', max: 500, min: 3);
  if (reason != null && c.mounted)
    await perform(
        c,
        () => db.from('feed_reports').insert({
              'post_id': id,
              'reporter_user_id': uid,
              'reason': 'Diğer',
              'details': reason
            }),
        () async {});
}

class SalonAccount extends StatelessWidget {
  final bool owner, employee;
  final VoidCallback? joined;
  const SalonAccount(
      {super.key, this.owner = false, this.employee = false, this.joined});
  Future<List<RowData>> load() async {
    final profile =
        await db.from('profiles').select('full_name').eq('id', uid).single();
    if (!owner) return [profile];
    final salons = await db
        .from('businesses')
        .select('id,name,address,status')
        .eq('owner_id', uid);
    return [profile, ...salons];
  }

  Future<void> apply(BuildContext c, Future<void> Function() refresh) async {
    final application = await showDialog<RowData>(
        context: c,
        builder: (_) =>
            const SalonDetailsEditor(name: '', address: '', application: true));
    if (application == null || !c.mounted) return;
    await perform(
        c,
        () => db.rpc('create_business_application', params: {
              'p_name': application['name'],
              'p_address': application['address']
            }),
        refresh);
  }

  Future<void> invite(BuildContext c, String id) async {
    final displayName = await ask(c, 'Çalışanın adı');
    if (displayName == null || !c.mounted) return;
    await perform(c, () async {
      final token = await db.rpc('create_employee_invite',
          params: {'p_business_id': id, 'p_display_name': displayName});
      if (!c.mounted) return;
      await showDialog<void>(
          context: c,
          builder: (d) => AlertDialog(
                  scrollable: true,
                  icon: const Icon(Icons.mark_email_unread_outlined),
                  title: const Text('Çalışan daveti'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text(
                        '7 gün geçerli bu tek kullanımlık kodu yalnızca davet ettiğin çalışanla paylaş.'),
                    const SizedBox(height: 12),
                    Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                            color: salonRose,
                            borderRadius: BorderRadius.circular(14)),
                        child: SelectableText(token,
                            style: Theme.of(d).textTheme.titleLarge?.copyWith(
                                letterSpacing: 2,
                                color: salonWine,
                                fontWeight: FontWeight.w700)))
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(d),
                        child: const Text('Kapat')),
                    FilledButton(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: token));
                          if (d.mounted) Navigator.pop(d);
                        },
                        child: const Text('Kopyala'))
                  ]));
    }, () async {});
  }

  Future<void> join(BuildContext c) async {
    final code =
        await ask(c, 'Çalışan davet kodu', min: 10, max: 10, invitation: true);
    if (code == null || !c.mounted) return;
    try {
      final name = await db.rpc('salon_invite_name', params: {'p_code': code});
      if (name == null) throw StateError('invalid');
      if (!c.mounted ||
          !await confirm(
              c, '$name ekibine çalışan olarak katılmak istiyor musun?'))
        return;
      await db.rpc('claim_employee_invite', params: {'p_code': code});
      if (c.mounted) joined?.call();
    } catch (_) {
      if (c.mounted)
        ScaffoldMessenger.of(c).showSnackBar(const SnackBar(
            content: Text(
                'Davet doğrulanamadı. Kodu ve geçerlilik süresini kontrol et.')));
    }
  }

  @override
  Widget build(BuildContext context) => DataList(
      load: load,
      content: (c, data, refresh) {
        final name = (data.first['full_name'] as String? ?? '').trim();
        final role = owner
            ? 'İşletme sahibi'
            : employee
                ? 'Çalışan'
                : 'Müşteri';
        return [
          Material(
              color: salonWine,
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: Ink(
                  decoration: const BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xff381722), salonWine])),
                  child: InkWell(
                      onTap: () async {
                        final value = await ask(c, 'Ad soyad', initial: name);
                        if (value != null && c.mounted) {
                          await perform(
                              c,
                              () => db.rpc('salon_profile',
                                  params: {'p_name': value}),
                              refresh);
                        }
                      },
                      child: Stack(alignment: Alignment.topCenter, children: [
                        for (final size in [200.0, 232.0, 264.0])
                          Positioned(
                              right: -size * .54,
                              bottom: -size * .5,
                              child: IgnorePointer(
                                  child: Container(
                                      width: size,
                                      height: size,
                                      decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                              color:
                                                  const Color(0x38f8d4b1)))))),
                        Padding(
                            padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Container(
                                      width: 72,
                                      height: 72,
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                              color: const Color(0xffefcfb1))),
                                      child: name.isEmpty
                                          ? const CircleAvatar(
                                              backgroundColor: salonRose,
                                              child: Icon(
                                                  Icons.person_outline_rounded,
                                                  color: salonWine))
                                          : SalonInitials(name, radius: 31)),
                                  const SizedBox(height: 12),
                                  Text(name.isEmpty ? 'Adını ekle' : name,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          fontFamily: 'Bodoni',
                                          color: Colors.white,
                                          fontSize: 27,
                                          height: 1.15,
                                          fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 6),
                                  Text(role,
                                      style: const TextStyle(
                                          color: Color(0xffffe2cc),
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: .5))
                                ])),
                        const Positioned(
                            right: 14,
                            top: 14,
                            child: Tooltip(
                                message: 'Ad soyadı düzenle',
                                child: CircleAvatar(
                                    radius: 18,
                                    backgroundColor: Color(0x25ffffff),
                                    child: Icon(Icons.edit_outlined,
                                        size: 17, color: Colors.white)))),
                      ])))),
          const _GroupTitle('Hesabım'),
          Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                if (!owner && !employee)
                  _Item(
                      Icons.favorite_outline,
                      'Favori salonlarım',
                      () => openSection(c, 'Favoriler',
                          const SalonSearch(favoritesOnly: true))),
                if (owner && data.length > 1)
                  _Item(
                      Icons.insights_outlined,
                      'Raporlar ve müşteriler',
                      () => openSection(
                          c, 'Salon raporları', const SalonReports())),
                if ((!owner && !employee) || (owner && data.length > 1))
                  const Divider(height: 1, indent: 68),
                _Item(Icons.calendar_month_outlined, 'Randevularım',
                    () => openSection(c, 'Takvim', Agenda(owner: owner))),
                const Divider(height: 1, indent: 68),
                _Item(Icons.notifications_none, 'Bildirimler',
                    () => openSection(c, 'Bildirimler', const Notices())),
              ])),
          if (!owner && !employee) ...[
            const _GroupTitle('Salon ekibi'),
            Card(
                clipBehavior: Clip.antiAlias,
                child: _Item(Icons.group_add_outlined,
                    'Çalışan davetini kabul et', () => join(c))),
          ],
          if (owner) const _GroupTitle('İşletmem'),
          if (owner && data.length == 1)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Salonunu ekle',
                              style: Theme.of(c).textTheme.titleMedium),
                          const SizedBox(height: 6),
                          const Text(
                              'Başvurun onaylanınca Salon bölümünden hizmetlerini ve çalışma saatlerini ekleyebilirsin.'),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                              onPressed: () => apply(c, refresh),
                              icon: const Icon(Icons.storefront_outlined),
                              label: const Text('Salon başvurusu oluştur')),
                        ]))),
          for (final b in data.skip(1))
            Card(
                clipBehavior: Clip.antiAlias,
                child: Column(children: [
                  ListTile(
                      leading: const _Medallion(Icons.storefront_outlined),
                      title: Text(b['name'],
                          style: Theme.of(c).textTheme.titleMedium),
                      subtitle: Text(b['address'] ?? '')),
                  const Divider(height: 1, indent: 68),
                  if (b['status'] == 'active')
                    _Item(Icons.group_add_outlined, 'Çalışan davet et',
                        () => invite(c, b['id']))
                  else
                    Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                            switch (b['status']) {
                              'pending' => 'Başvurun onay bekliyor',
                              'rejected' => 'Başvurun reddedildi',
                              _ => 'İşletme aktif değil'
                            },
                            style: const TextStyle(
                                color: salonWine, fontWeight: FontWeight.w600)))
                ])),
        ];
      });
}

class _Medallion extends StatelessWidget {
  const _Medallion(this.icon);
  final IconData icon;
  @override
  Widget build(BuildContext context) => CircleAvatar(
      radius: 19,
      backgroundColor: salonRose,
      child: Icon(icon, color: salonWine, size: 20));
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 5),
      child: Text(text,
          style: const TextStyle(
              fontFamily: 'Bodoni',
              fontWeight: FontWeight.w600,
              fontSize: 22,
              color: salonInk)));
}

class _Item extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Item(this.icon, this.label, this.onTap);
  @override
  Widget build(BuildContext c) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
      leading: _Medallion(icon),
      title: Text(label,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
      trailing:
          const Icon(Icons.chevron_right_rounded, color: salonWine, size: 20),
      onTap: onTap);
}

class AdminList extends StatelessWidget {
  final int section;
  const AdminList(this.section, {super.key});
  Future<List<RowData>> load() async {
    if (section == 0)
      return rows(await db.rpc('admin_list_businesses'))
          .where((b) => b['status'] == 'pending')
          .toList();
    if (section == 1)
      return rows(await db.rpc('admin_list_discover_businesses'))
          .where((b) => b['status'] == 'active')
          .toList();
    return await db
        .from('feed_reports')
        .select('id,reason,details,feed_posts(caption)')
        .eq('status', 'pending');
  }

  @override
  Widget build(BuildContext context) => DataList(
      load: load,
      content: (c, data, refresh) => [
            SalonHeading(
                [
                  'Bekleyen başvurular',
                  'Keşfet görünürlüğü',
                  'İçerik bildirimleri'
                ][section],
                [
                  Icons.approval_outlined,
                  Icons.explore_outlined,
                  Icons.flag_outlined
                ][section]),
            const SizedBox(height: 12),
            if (data.isEmpty)
              SalonEmpty('Listelenecek kayıt yok.', Icons.task_alt_rounded,
                  hint: [
                    'Yeni salon başvuruları burada görünecek.',
                    'Onaylı salonlar burada görünecek.',
                    'İnceleme bekleyen bir bildirim yok.'
                  ][section])
            else
              Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Text(
                      [
                        '${data.length} başvuru kararını bekliyor.',
                        'Yayın hakkı olan salonları Keşfet’te gösterebilirsin.',
                        '${data.length} bildirim inceleme bekliyor.'
                      ][section],
                      style: Theme.of(c).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(c).colorScheme.onSurfaceVariant))),
            for (final a in data)
              if (section == 1)
                Card(
                    clipBehavior: Clip.antiAlias,
                    child: SwitchListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            vertical: 8, horizontal: 16),
                        title: Text(a['name'],
                            style: Theme.of(c).textTheme.titleMedium),
                        subtitle: Text(a['discover_paid'] == true
                            ? a['address'] ?? ''
                            : 'Keşfet erişim hakkı yok'),
                        value: a['discover_enabled'] == true,
                        onChanged: a['discover_paid'] != true
                            ? null
                            : (v) => perform(
                                c,
                                () => db.rpc('admin_set_discover_visibility',
                                        params: {
                                          'p_business_id': a['id'],
                                          'p_enabled': v
                                        }),
                                refresh)))
              else
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  titleTextStyle:
                                      Theme.of(c).textTheme.titleMedium,
                                  leading: _Medallion(section == 0
                                      ? Icons.storefront_outlined
                                      : Icons.flag_outlined),
                                  title: Text(section == 0
                                      ? a['name']
                                      : a['details'] ?? a['reason']),
                                  subtitle: Text(section == 0
                                      ? a['address'] ?? ''
                                      : a['feed_posts']?['caption'] ??
                                          'İçerik görünmüyor')),
                              const Divider(height: 24),
                              Align(
                                  alignment: Alignment.centerRight,
                                  child: Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      alignment: WrapAlignment.end,
                                      children: [
                                        for (final accept in [false, true])
                                          FilledButton(
                                              style: accept
                                                  ? null
                                                  : FilledButton.styleFrom(
                                                      backgroundColor:
                                                          salonRose,
                                                      foregroundColor:
                                                          salonWine),
                                              onPressed: () async {
                                                final decision = section == 0
                                                    ? "${a['name']} başvurusu ${accept ? 'onaylansın mı?' : 'reddedilsin mi?'}"
                                                    : accept
                                                        ? 'Bu gönderi gizlensin mi?'
                                                        : 'Bu bildirim reddedilsin mi?';
                                                if (!await confirm(
                                                        c, decision) ||
                                                    !c.mounted) return;
                                                await perform(c, () async {
                                                  if (section == 0) {
                                                    await db.rpc(
                                                        'admin_set_business_status',
                                                        params: {
                                                          'p_business_id':
                                                              a['id'],
                                                          'p_status': accept
                                                              ? 'active'
                                                              : 'rejected'
                                                        });
                                                  } else {
                                                    await db.rpc(
                                                        'salon_moderate',
                                                        params: {
                                                          'p_id': a['id'],
                                                          'p_hide': accept
                                                        });
                                                  }
                                                }, refresh);
                                              },
                                              child: Text(section == 0
                                                  ? (accept
                                                      ? 'Onayla'
                                                      : 'Reddet')
                                                  : (accept
                                                      ? 'Gönderiyi gizle'
                                                      : 'Bildirimi reddet')))
                                      ]))
                            ])))
          ]);
}
