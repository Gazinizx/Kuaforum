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
                  title: Text(label),
                  content: SingleChildScrollView(
                      child: TextFormField(
                          autofocus: true,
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
                  title: const Text('Çalışan daveti'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text(
                        '7 gün geçerli bu tek kullanımlık kodu yalnızca davet ettiğin çalışanla paylaş.'),
                    const SizedBox(height: 12),
                    SelectableText(token,
                        style: Theme.of(d)
                            .textTheme
                            .titleLarge
                            ?.copyWith(letterSpacing: 2))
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
        final name = data.first['full_name'] as String? ?? '';
        return [
          Card(
              color: Theme.of(c).colorScheme.primaryContainer,
              child: ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  leading: CircleAvatar(
                      backgroundColor: Theme.of(c).colorScheme.surface,
                      child: name.trim().isEmpty
                          ? const Icon(Icons.person_outline)
                          : Text(name.trim().characters.first.toUpperCase())),
                  title: Text(name.isEmpty ? 'Adını ekle' : name),
                  subtitle: Text(owner
                      ? 'İşletme sahibi'
                      : employee
                          ? 'Çalışan'
                          : 'Müşteri'),
                  trailing: const Tooltip(
                      message: 'Ad soyadı düzenle',
                      child: Icon(Icons.edit_outlined)),
                  onTap: () async {
                    final value = await ask(c, 'Ad soyad', initial: name);
                    if (value != null && c.mounted)
                      await perform(
                          c,
                          () => db
                              .rpc('salon_profile', params: {'p_name': value}),
                          refresh);
                  })),
          const SizedBox(height: 8),
          if (!owner && !employee) ...[
            ListTile(
                leading: const Icon(Icons.favorite_outline),
                title: const Text('Favori salonlarım'),
                onTap: () => openSection(
                    c, 'Favoriler', const SalonSearch(favoritesOnly: true))),
            ListTile(
                leading: const Icon(Icons.group_add_outlined),
                title: const Text('Çalışan davetini kabul et'),
                onTap: () => join(c)),
          ],
          if (owner && data.length > 1)
            ListTile(
                leading: const Icon(Icons.insights),
                title: const Text('Raporlar ve müşteriler'),
                onTap: () =>
                    openSection(c, 'Salon raporları', const SalonReports())),
          if (owner && data.length == 1)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(16),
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
                child: Column(children: [
              ListTile(
                  title: Text(b['name']), subtitle: Text(b['address'] ?? '')),
              if (b['status'] == 'active')
                ListTile(
                    leading: const Icon(Icons.group_add_outlined),
                    title: const Text('Çalışan davet et'),
                    onTap: () => invite(c, b['id']))
              else
                Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(switch (b['status']) {
                      'pending' => 'Başvurun onay bekliyor',
                      'rejected' => 'Başvurun reddedildi',
                      _ => 'İşletme aktif değil'
                    }))
            ])),
          ListTile(
              leading: const Icon(Icons.calendar_month),
              title: const Text('Randevularım'),
              onTap: () => openSection(c, 'Takvim', Agenda(owner: owner))),
          ListTile(
              leading: const Icon(Icons.notifications_none),
              title: const Text('Bildirimler'),
              onTap: () => openSection(c, 'Bildirimler', const Notices())),
        ];
      });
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
            Text(
                [
                  'Bekleyen başvurular',
                  'Keşfet görünürlüğü',
                  'İçerik bildirimleri'
                ][section],
                style: Theme.of(c).textTheme.headlineSmall),
            if (data.isEmpty) const Text('Listelenecek kayıt yok.'),
            for (final a in data)
              if (section == 1)
                SwitchListTile(
                    title: Text(a['name']),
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
                            refresh))
              else
                Card(
                    child: Column(children: [
                  ListTile(
                      title: Text(section == 0
                          ? a['name']
                          : a['details'] ?? a['reason']),
                      subtitle: Text(section == 0
                          ? a['address'] ?? ''
                          : a['feed_posts']?['caption'] ??
                              'İçerik görünmüyor')),
                  Wrap(children: [
                    for (final accept in [false, true])
                      TextButton(
                          onPressed: () async {
                            if (!await confirm(
                                    c, 'Bu kararı kaydetmek istiyor musun?') ||
                                !c.mounted) return;
                            await perform(c, () async {
                              if (section == 0) {
                                await db.rpc('admin_set_business_status',
                                    params: {
                                      'p_business_id': a['id'],
                                      'p_status': accept ? 'active' : 'rejected'
                                    });
                              } else {
                                await db.rpc('salon_moderate', params: {
                                  'p_id': a['id'],
                                  'p_hide': accept
                                });
                              }
                            }, refresh);
                          },
                          child: Text(section == 0
                              ? (accept ? 'Onayla' : 'Reddet')
                              : (accept
                                  ? 'Gönderiyi gizle'
                                  : 'Bildirimi reddet')))
                  ])
                ]))
          ]);
}
