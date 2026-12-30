import 'dart:async';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'dart:io';
import 'admin_directory.dart';
import 'chat_widgets.dart';
import 'feed_browser.dart';
import 'customer.dart';
import 'management.dart';
import 'agenda.dart';
import 'salon_account.dart';
import 'salon_theme.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';
import 'data/account_status.dart';
import 'data/kuaforum_feed_repository.dart';
import 'data/kuaforum_messaging_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://zhvfudtdnvgsqywojjrz.supabase.co',
    publishableKey: 'sb_publishable_TQrHgIVWUTdaxB_-OrGzWA_pAK4cj57',
  );
  runApp(const KuaforumApp());
}

const wine = Color(0xFF8E2947);
const rose = Color(0xFFC65B79);
const blush = Color(0xFFF7DDE3);
const cream = Color(0xFFFFF8F6);
const ink = Color(0xFF39252C);
const muted = Color(0xFF927B82);

class KuaforumApp extends StatelessWidget {
  final bool autoResume;
  const KuaforumApp({super.key, this.autoResume = true});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale("tr", "TR"),
    supportedLocales: const [Locale("tr", "TR")],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    title: 'Kuaförüm',
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: cream,
      colorScheme: ColorScheme.fromSeed(seedColor: wine, primary: wine, surface: cream),
      fontFamily: 'Roboto',
      appBarTheme: const AppBarTheme(backgroundColor: cream, foregroundColor: ink, elevation: 0, centerTitle: false),
    ),
    home: LoginEntryPage(autoResume: autoResume),
  );
}


class LoginEntryPage extends StatefulWidget {
  final bool autoResume;
  const LoginEntryPage({super.key, this.autoResume = true});
  @override
  State<LoginEntryPage> createState() => _LoginEntryPageState();
}

class _LoginEntryPageState extends State<LoginEntryPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool isRegister = false;
  bool busy = false;
  bool obscurePassword = true;
  String accountType = 'customer';
  String message = '';

  @override
  void initState() {
    super.initState();
    if (!widget.autoResume) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null && mounted) _openAccount(user.id);
    });
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final mail = email.text.trim();
    if (mail.isEmpty || !mail.contains('@')) {
      setState(() => message = 'Geçerli bir e-posta adresi gir.');
      return;
    }
    if (password.text.isEmpty || (isRegister && password.text.length < 8)) {
      setState(() => message = isRegister
          ? 'Şifre en az 8 karakter olmalı.'
          : 'Şifreni gir.');
      return;
    }
    setState(() { busy = true; message = ''; });
    try {
      final auth = Supabase.instance.client.auth;
      if (isRegister) {
        final result = await auth.signUp(
          email: mail,
          password: password.text,
          data: {'account_type': accountType},
        );
        if (result.session == null) {
          setState(() => message = 'Doğrulama bağlantısı e-posta adresine gönderildi. E-postanı kontrol et.');
        } else if (result.user != null) {
          await _openAccount(result.user!.id);
        }
      } else {
        final result = await auth.signInWithPassword(email: mail, password: password.text);
        if (result.user == null) throw AuthException('Giriş yapılamadı.');
        await _openAccount(result.user!.id);
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => message = error.message);
    } catch (error) {
      if (mounted) setState(() => message = 'İşlem tamamlanamadı. Bilgilerini ve bağlantını kontrol et.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _openAccount(String userId) async {
    final client = Supabase.instance.client;
    try {
      final profile = await loadAccountStatus(client);
      if (!mounted) return;
      if (profile == null) {
        await client.auth.signOut();
        setState(() => message = 'Hesap profili bulunamadı. Destek ekibiyle iletişime geç.');
        return;
      }
      if (profile['is_blocked'] == true) {
        await client.auth.signOut();
        setState(() => message = 'Bu hesabın uygulamaya erişimi kısıtlanmış.');
        return;
      }
      AppRole role;
      if (profile['is_admin'] == true) {
        role = AppRole.admin;
      } else {
        final employees = await client.from('employees').select('id')
            .eq('user_id', userId).eq('is_active', true).limit(1);
        if (!mounted) return;
        // A salon application creates an employee record for its owner too.
        if (profile['account_type'] == 'business_owner') {
          role = AppRole.owner;
        } else if (employees.isNotEmpty) {
          role = AppRole.employee;
        } else {
          role = AppRole.customer;
        }
      }
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => RoleShell(role: role)),
        (route) => false,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => message = 'Hesap bilgileri yüklenemedi. Tekrar dene.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                Center(child: Container(
                  width: 82, height: 82,
                  decoration: BoxDecoration(color: blush, borderRadius: BorderRadius.circular(26)),
                  child: const Icon(Icons.content_cut_rounded, size: 45, color: wine),
                )),
                const SizedBox(height: 15),
                const Text('Kuaförüm', textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: wine, letterSpacing: -1.2)),
                const Text('Güzelliğin Yeni Adresi ♡', textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: muted, fontStyle: FontStyle.italic)),
                const SizedBox(height: 34),
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: blush),
                    boxShadow: [BoxShadow(color: wine.withOpacity(.07), blurRadius: 24, offset: const Offset(0, 9))],
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(isRegister ? 'Hesabını oluştur' : 'Tekrar hoş geldin',
                      style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: ink)),
                    const SizedBox(height: 6),
                    Text(isRegister ? 'Kuaförüm ailesine katıl.' : 'Devam etmek için hesabına giriş yap.',
                      style: const TextStyle(color: muted, fontSize: 13)),
                    if (isRegister) ...[
                      const SizedBox(height: 20),
                      const Text('HESAP TÜRÜ', style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1)),
                      const SizedBox(height: 8),
                      SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: 'customer', label: Text('Müşteri')),
                          ButtonSegment(value: 'business_owner', label: Text('İşletme')),
                        ],
                        selected: {accountType},
                        onSelectionChanged: (value) => setState(() => accountType = value.first),
                      ),
                    ],
                    const SizedBox(height: 20),
                    const Text('E-POSTA ADRESİ', style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1)),
                    const SizedBox(height: 7),
                    TextField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: InputDecoration(
                        hintText: 'ornek@email.com',
                        prefixIcon: const Icon(Icons.mail_outline_rounded, color: wine),
                        filled: true, fillColor: cream,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('ŞİFRE', style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1)),
                    const SizedBox(height: 7),
                    TextField(
                      controller: password,
                      obscureText: obscurePassword,
                      autofillHints: const [AutofillHints.password],
                      decoration: InputDecoration(
                        hintText: 'Şifreni gir',
                        prefixIcon: const Icon(Icons.lock_outline_rounded, color: wine),
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => obscurePassword = !obscurePassword),
                          icon: Icon(obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                        ),
                        filled: true, fillColor: cream,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                      ),
                      onSubmitted: (_) => busy ? null : submit(),
                    ),
                    if (isRegister && accountType == 'business_owner')
                      const Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: Text('İşletme hesabı, başvuru ve yönetici onayı sonrasında aktif edilir.',
                          style: TextStyle(color: muted, fontSize: 11)),
                      ),
                    if (message.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(color: blush.withOpacity(.55), borderRadius: BorderRadius.circular(12)),
                        child: Text(message, style: const TextStyle(color: wine, fontSize: 12, height: 1.4)),
                      ),
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: busy ? null : submit,
                        style: FilledButton.styleFrom(backgroundColor: wine, foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
                        child: busy
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : Text(isRegister ? 'Hesap oluştur' : 'Giriş yap', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: busy ? null : () => setState(() { isRegister = !isRegister; message = ''; }),
                      child: Text(isRegister ? 'Zaten hesabın var mı? Giriş yap' : 'Hesabın yok mu? Kayıt ol',
                        style: const TextStyle(color: wine, fontWeight: FontWeight.w700)),
                    ),
                  ]),
                ),
                const SizedBox(height: 22),
                const Text('GÜVENLİ • KOLAY • KİŞİSEL', textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 10, letterSpacing: 1.7, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}


enum AppRole { customer, employee, owner, admin }

class RolePicker extends StatelessWidget {
  const RolePicker({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(22), children: [
      const SizedBox(height: 18),
      Center(child: Container(width: 88, height: 88, decoration: BoxDecoration(color: blush, borderRadius: BorderRadius.circular(28)), child: const Icon(Icons.spa_rounded, size: 52, color: wine))),
      const SizedBox(height: 14),
      const Text('Kuaförüm', textAlign: TextAlign.center, style: TextStyle(fontSize: 38, fontWeight: FontWeight.w800, color: wine, letterSpacing: -1.5)),
      const Text('Güzelliğin Yeni Adresi ♡', textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontStyle: FontStyle.italic, color: ink)),
      const SizedBox(height: 34),
      const Text('Devam etmek için rolünü seç', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: ink)),
      const SizedBox(height: 14),
      _role(context, AppRole.customer, 'Müşteri', 'Salonları keşfet, stilini bul ve randevunu oluştur.', Icons.favorite_rounded),
      _role(context, AppRole.employee, 'Çalışan', 'Çalışmalarını paylaş, randevularını ve mesajlarını yönet.', Icons.content_cut_rounded),
      _role(context, AppRole.owner, 'İşletme Sahibi', 'Salonunu, ekibini, müşterilerini ve randevularını yönet.', Icons.storefront_rounded),
      _role(context, AppRole.admin, 'Ana Yönetici', 'Platformu, işletmeleri ve keşfet görünürlüğünü yönet.', Icons.admin_panel_settings_rounded),
      const SizedBox(height: 18),
      const Text('Tasarım ön izlemesi • Örnek içerikler kullanılır', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12)),
    ])),
  );
  Future<void> _openRole(BuildContext context, AppRole role) async {
    final email = TextEditingController();
    final password = TextEditingController();
    final credentials = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Test hesabıyla devam et'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'E-posta')),
          TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Şifre')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Devam et')),
        ],
      ),
    );
    if (credentials != true || !context.mounted) return;
    try {
      final auth = Supabase.instance.client;
      final response = await auth.auth.signInWithPassword(
        email: email.text.trim(),
        password: password.text,
      );
      final user = response.user;
      if (user == null) throw AuthException('Oturum açılamadı.');
      final profile = await loadAccountStatus(auth);
      if (profile == null || profile['is_blocked'] == true) {
        await auth.auth.signOut();
        throw AuthException('Bu hesap uygulamaya erişemiyor.');
      }
      var allowed = false;      switch (role) {
        case AppRole.admin:
          allowed = profile['is_admin'] == true;
          break;
        case AppRole.owner:
          allowed = profile['account_type'] == 'business_owner' && profile['is_admin'] != true;
          break;
        case AppRole.employee:
          final employee = await auth.from('employees').select('id')
              .eq('user_id', user.id).eq('is_active', true).limit(1);          allowed = employee.isNotEmpty;
          break;
        case AppRole.customer:
          allowed = profile['account_type'] == 'customer' && profile['is_admin'] != true;
          break;
      }
      if (!allowed) {
        await auth.auth.signOut();
        throw AuthException('Bu hesap seçtiğin role bağlı değil.');
      }
      if (!context.mounted) return;
      Navigator.push(context, MaterialPageRoute(builder: (_) => RoleShell(role: role)));
    } on AuthException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message), backgroundColor: wine),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Giriş yapılamadı. Bağlantını ve hesap bilgilerini kontrol et.'), backgroundColor: wine),
        );
      }
    } finally {
      email.dispose();
      password.dispose();
    }
  }
  Widget _role(BuildContext context, AppRole role, String title, String subtitle, IconData icon) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => _openRole(context, role),
      child: Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: blush), boxShadow: [BoxShadow(color: wine.withOpacity(.05), blurRadius: 16, offset: const Offset(0, 5))]), child: Row(children: [
        Container(width: 48, height: 48, decoration: BoxDecoration(color: blush, borderRadius: BorderRadius.circular(15)), child: Icon(icon, color: wine, size: 25)),
        const SizedBox(width: 13), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: ink)), const SizedBox(height: 3), Text(subtitle, style: const TextStyle(color: muted, fontSize: 12))])),
        const Icon(Icons.chevron_right_rounded, color: wine),
      ])),
    ),
  );
}

class RoleShell extends StatefulWidget {
  final AppRole role;
  const RoleShell({super.key, required this.role});
  @override
  State<RoleShell> createState() => _RoleShellState();
}

class _RoleShellState extends State<RoleShell> {
  int index = 0;
  int unread = 0;
  int request = 0;
  bool signingOut = false;
  late final AppLifecycleListener lifecycle;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(onResume: updateBadge);
    updateBadge();
  }

  @override
  void dispose() {
    lifecycle.dispose();
    super.dispose();
  }

  Future<void> updateBadge() async {
    if (!mounted || widget.role == AppRole.admin || signingOut) return;
    final version = ++request;
    try {
      final count = await db
          .from('salon_notifications')
          .count(CountOption.exact)
          .eq('user_id', uid)
          .eq('is_read', false);
      if (mounted && version == request && count != unread)
        setState(() => unread = count);
    } catch (_) {
      // Leave the notification screen available when the count is offline.
    }
  }

  Future<void> exitAccount() async {
    if (signingOut) return;
    final leave = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: const Text('Oturum kapatılsın mı?'),
                content: const Text(
                    'Bu cihazdan çıkış yapacaksın. Kaydedilmemiş taslaklar silinecek.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Vazgeç')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Çıkış yap')),
                ]));
    if (leave != true || !mounted) return;
    setState(() => signingOut = true);
    try {
      await db.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      if (!mounted) return;
      if (db.auth.currentSession != null) {
        setState(() => signingOut = false);
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Oturum kapatılamadı. Tekrar dene.')));
        return;
      }
    }
    if (mounted)
      Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
              builder: (_) => const LoginEntryPage(autoResume: false)),
          (_) => false);
  }

  late final destinations = switch (widget.role) {
    AppRole.customer => [
        ('Salonlar', Icons.storefront, const SalonSearch()),
        ('Keşfet', Icons.diamond_outlined, const DiscoverPage(customer: true)),
        (
          'Takip',
          Icons.favorite_outline,
          const DiscoverPage(following: true, customer: true)
        ),
        ('Mesajlar', Icons.chat_bubble_outline, const MessagesPage()),
        (
          'Profil',
          Icons.person_outline,
          SalonAccount(
            joined: () {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => const RoleShell(role: AppRole.employee),
                ),
              );
            },
          ),
        ),
      ],
    AppRole.employee => [
        ('Takvim', Icons.calendar_month, const Agenda()),
        ('İzinler', Icons.event_busy, const SalonManagement(employee: true)),
        ('Paylaş', Icons.add_circle_outline, const SharePage()),
        ('Mesajlar', Icons.chat_bubble_outline, const MessagesPage()),
        ('Profil', Icons.person_outline, const SalonAccount(employee: true)),
      ],
    AppRole.owner => [
        ('Takvim', Icons.calendar_month, const Agenda(owner: true)),
        ('Salon', Icons.storefront, const SalonManagement()),
        (
          'Paylaş',
          Icons.add_circle_outline,
          const SharePage(businessPost: true)
        ),
        ('Mesajlar', Icons.chat_bubble_outline, const MessagesPage()),
        ('Profil', Icons.person_outline, const SalonAccount(owner: true)),
      ],
    AppRole.admin => [
        ('Başvurular', Icons.fact_check_outlined, const AdminList(0)),
        ('Keşfet', Icons.explore_outlined, const AdminList(1)),
        ('Şikâyetler', Icons.flag_outlined, const AdminList(2)),
        ('Kullanıcılar', Icons.group_outlined, const AdminDirectory()),
      ],
  };
  @override
  Widget build(BuildContext context) => Theme(
      data: salonTheme(),
      child: Scaffold(
        appBar: AppBar(
          title: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Kuaförüm',
                style: TextStyle(color: wine, fontWeight: FontWeight.w800),
              )),
          actions: [
            if (widget.role == AppRole.customer)
              IconButton(
                tooltip: 'Randevularım',
                onPressed: () => openSection(context, 'Takvim', const Agenda()),
                icon: const Icon(Icons.calendar_month),
              ),
            if (widget.role == AppRole.owner) ...[
              IconButton(
                tooltip: 'Keşfet',
                onPressed: () =>
                    openSection(context, 'Keşfet', const DiscoverPage()),
                icon: const Icon(Icons.explore_outlined),
              ),
              IconButton(
                tooltip: 'Takip',
                onPressed: () => openSection(
                    context, 'Takip', const DiscoverPage(following: true)),
                icon: const Icon(Icons.favorite_outline),
              ),
            ],
            if (widget.role != AppRole.admin)
              IconButton(
                tooltip: 'Bildirimler',
                onPressed: () async {
                  await openSection(context, 'Bildirimler', const Notices());
                  await updateBadge();
                },
                icon: Badge.count(
                    count: unread,
                    isLabelVisible: unread > 0,
                    child: const Icon(Icons.notifications_none_rounded)),
              ),
            IconButton(
                tooltip: 'Çıkış yap',
                icon: const Icon(Icons.logout_rounded),
                onPressed: signingOut ? null : exitAccount),
          ],
        ),
        body: IndexedStack(
          index: index,
          children: [
            for (final (i, d) in destinations.indexed)
              if (i == index || d.$3 is SharePage)
                d.$3
              else
                const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (v) {
            setState(() => index = v);
            updateBadge();
          },
          labelBehavior: MediaQuery.sizeOf(context).width < 370 ||
                  MediaQuery.textScalerOf(context).scale(12) > 15
              ? NavigationDestinationLabelBehavior.onlyShowSelected
              : NavigationDestinationLabelBehavior.alwaysShow,
          backgroundColor: Colors.white,
          indicatorColor: blush,
          height: 68,
          destinations: [
            for (final d in destinations)
              NavigationDestination(icon: Icon(d.$2), label: d.$1),
          ],
        ),
      ));
}

class PageBody extends StatelessWidget {
  final List<Widget> children;
  const PageBody({super.key, required this.children});
  @override
  Widget build(BuildContext context) => ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 24), children: children);
}

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({
    super.key,
    this.following = false,
    this.customer = false,
  });
  final bool following, customer;
  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  final repository = KuaforumFeedRepository();
  @override
  Widget build(BuildContext context) => FeedBrowser(
    following: widget.following,
    load: (offset, limit) => widget.following
        ? repository.fetchFollowingFeed(offset: offset, limit: limit)
        : repository.fetchDiscoverFeed(offset: offset, limit: limit),
    card: (post) => LiveFeedPostCard(
      post: post,
      repository: repository,
      isCustomer: widget.customer,
    ),
  );
}
class LiveFeedPostCard extends StatefulWidget {
  final KuaforumFeedPost post;
  final KuaforumFeedRepository repository;
  final bool isCustomer;
  const LiveFeedPostCard({super.key, required this.post, required this.repository,required this.isCustomer});
  @override
  State<LiveFeedPostCard> createState() => _LiveFeedPostCardState();
}

class _LiveFeedPostCardState extends State<LiveFeedPostCard> {
  late bool liked;
  late int likes;
  bool busy = false;
  bool followingBusiness = false;
  bool followingAuthor = false;
  bool followStateLoaded = false;

  bool openingChat = false;

  @override
  void initState() {
    super.initState();
    liked = widget.post.isLikedByMe;
    likes = widget.post.likeCount;
    loadFollowState();
  }

  Future<void> loadFollowState() async {
    if (widget.post.isOwnPost) return;
    try {
      final (business,author) = await (
        widget.post.businessId.isEmpty ? Future.value(false) : widget.repository.isFollowingBusiness(widget.post.businessId),
        widget.post.isEmployeePost
          ? widget.repository.isFollowingUser(widget.post.authorUserId)
          : Future.value(false),
      ).wait;
      if (!mounted) return;
      setState(() {
        followingBusiness = business;
        followingAuthor = author;
        followStateLoaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => followStateLoaded = true);
    }
  }

  Future<void> toggleBusinessFollow() async {
    final wasFollowing = followingBusiness;
    setState(() => followingBusiness = !wasFollowing);
    try {
      if (wasFollowing) {
        await widget.repository.unfollowBusiness(widget.post.businessId);
      } else {
        await widget.repository.followBusiness(widget.post.businessId);
      }
    } catch (_) {
      if (mounted) {
        setState(() => followingBusiness = wasFollowing);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('İşletme takibi güncellenemedi.')));
      }
    }
  }

  Future<void> toggleAuthorFollow() async {
    final wasFollowing = followingAuthor;
    setState(() => followingAuthor = !wasFollowing);
    try {
      if (wasFollowing) {
        await widget.repository.unfollowUser(widget.post.authorUserId);
      } else {
        await widget.repository.followUser(widget.post.authorUserId);
      }
    } catch (_) {
      if (mounted) {
        setState(() => followingAuthor = wasFollowing);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Çalışan takibi güncellenemedi.')));
      }
    }
  }

  Future<void> openEmployeeChat() async {
    if (openingChat) return;
    setState(() => openingChat = true);
    try {
      final conversationId = await KuaforumMessagingRepository()
          .startEmployeeConversation(widget.post.authorUserId);
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(
        builder: (_) => ChatPage(
          conversationId: conversationId,
          title: widget.post.authorName,
          subtitle: widget.post.businessName,
        ),
      ));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sohbet açılamadı. Tekrar dene.'), backgroundColor: wine),
      );
    } finally {
      if (mounted) setState(() => openingChat = false);
    }
  }

  Future<void> toggleLike() async {
    if (busy) return;
    final previousLiked = liked;
    final previousLikes = likes;
    setState(() {
      busy = true;
      liked = !liked;
      likes += liked ? 1 : -1;
    });
    try {
      await widget.repository.toggleLike(widget.post.id, currentlyLiked: previousLiked);
    } catch (_) {
      if (mounted) {
        setState(() {
          liked = previousLiked;
          likes = previousLikes;
        });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Beğeni kaydedilemedi.')));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: blush),
      boxShadow: [BoxShadow(color: wine.withOpacity(.05), blurRadius: 16, offset: const Offset(0, 5))],
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const CircleAvatar(backgroundColor: blush, child: Icon(Icons.person, color: wine)),
        const SizedBox(width: 9),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.post.authorName, style: const TextStyle(fontWeight: FontWeight.bold, color: ink)),
          Text(widget.post.businessName, style: const TextStyle(color: muted, fontSize: 10)),
        ])),
        if (!widget.post.isOwnPost && followStateLoaded)
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_horiz, color: muted),
            onSelected: (value) {
              if (value == 'report') reportPost(context,widget.post.id);
              if (value == 'business') toggleBusinessFollow();
              if (value == 'author') toggleAuthorFollow();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value:'report',child:Text('Gönderiyi bildir')),
              if (widget.post.businessId.isNotEmpty) PopupMenuItem(value: 'business', child: Text(followingBusiness ? 'İşletmeyi takipten çık' : 'İşletmeyi takip et')),
              if (widget.post.isEmployeePost)
                PopupMenuItem(value: 'author', child: Text(followingAuthor ? 'Çalışanı takipten çık' : 'Çalışanı takip et')),
            ],
          )
        else if (!widget.post.isOwnPost)
          const SizedBox.square(dimension:18,child:CircularProgressIndicator(strokeWidth:2)),
      ]),
      const SizedBox(height: 12),
      ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: widget.post.mediaUrl.isEmpty ? const SizedBox(height:120,child:Center(child:Text('Medya kullanılamıyor.'))) : widget.post.isVideo
          ? InlineFeedVideo(url: widget.post.mediaUrl)
          : Image.network(
              widget.post.mediaUrl,
              height: 215,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                height: 215,
                color: blush,
                child: const Center(child: Icon(Icons.broken_image_outlined, color: wine, size: 42)),
              ),
            ),
      ),
      const SizedBox(height: 12),
      Text(widget.post.caption, style: const TextStyle(fontWeight: FontWeight.w600, color: ink)),
      const SizedBox(height: 9),
      Wrap(crossAxisAlignment:WrapCrossAlignment.center,spacing:14,runSpacing:6,children: [
        InkWell(
          onTap: toggleLike,
          child: Row(children: [
            Icon(liked ? Icons.favorite : Icons.favorite_border, color: rose),
            const SizedBox(width: 5),
            Text('$likes', style: const TextStyle(color: muted)),
          ]),
        ),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => FeedCommentsSheet(
              postId: widget.post.id,
              repository: widget.repository,
            ),
          ),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Icon(Icons.mode_comment_outlined, color: muted),
              SizedBox(width: 5),
              Text('Yorumlar', style: TextStyle(color: muted, fontSize: 12)),
            ]),
          ),
        ),
        Text(
          '${widget.post.createdAt.day}.${widget.post.createdAt.month}.${widget.post.createdAt.year}',
          style: const TextStyle(color: muted, fontSize: 10),
        ),
      ]),
      if (widget.isCustomer && widget.post.businessId.isNotEmpty && !widget.post.isOwnPost)
        SizedBox(width:double.infinity,child:FilledButton.icon(
          onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>SalonDetail(businessId:widget.post.businessId,staffId:widget.post.isEmployeePost?widget.post.authorUserId:null))),
          icon:const Icon(Icons.calendar_month),label:const Text('Salonu incele ve randevu al'))),
      if (widget.isCustomer && widget.post.isEmployeePost && !widget.post.isOwnPost) ...[
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: openingChat ? null : openEmployeeChat,
            icon: const Icon(Icons.chat_bubble_outline),
            label: Text(openingChat ? 'Sohbet açılıyor...' : 'Çalışana Mesaj Gönder'),
            style: OutlinedButton.styleFrom(
              foregroundColor: wine,
              side: const BorderSide(color: blush),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
        ),
      ],
    ]),
  );
}

class InlineFeedVideo extends StatefulWidget {
  final String url;
  const InlineFeedVideo({super.key, required this.url});

  @override
  State<InlineFeedVideo> createState() => _InlineFeedVideoState();
}

class _InlineFeedVideoState extends State<InlineFeedVideo> {
  VideoPlayerController? controller;
  bool loading = false;
  bool failed = false;

  Future<void> togglePlayback() async {
    if (loading || failed) return;
    final current = controller;
    if (current == null) {
      setState(() => loading = true);
      final next = VideoPlayerController.networkUrl(Uri.parse(widget.url));
      controller = next;
      try {
        await next.initialize();
        if (!mounted) return;
        await next.setLooping(false);
        await next.play();
        if (mounted) setState(() => loading = false);
      } catch (_) {
        if (!mounted) return;
        if (identical(controller, next)) controller = null;
        await next.dispose();
        if (!mounted) return;
        setState(() {
          loading = false;
          failed = true;
        });
      }
      return;
    }

    if (!current.value.isInitialized) return;
    if (current.value.isPlaying) {
      await current.pause();
    } else {
      await current.play();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (failed) {
      return Container(
        height: 215,
        width: double.infinity,
        color: ink,
        child: const Center(child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.videocam_off_outlined, color: Colors.white70, size: 38),
            SizedBox(height: 7),
            Text('Video oynatılamadı', style: TextStyle(color: Colors.white70)),
          ],
        )),
      );
    }

    final current = controller;
    if (current == null || !current.value.isInitialized) {
      return Container(
        height: 215,
        width: double.infinity,
        color: ink,
        child: Center(child: loading
            ? const CircularProgressIndicator(color: Colors.white)
            : Column(mainAxisSize: MainAxisSize.min, children: [
                IconButton.filled(
                  onPressed: togglePlayback,
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: wine,
                    fixedSize: const Size(62, 62),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 38),
                ),
                const SizedBox(height: 7),
                const Text('Videoyu oynat', style: TextStyle(color: Colors.white70)),
              ])),
      );
    }

    return AspectRatio(
      aspectRatio: current.value.aspectRatio > 0
          ? current.value.aspectRatio
          : 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Stack(fit: StackFit.expand, children: [
          VideoPlayer(current),
          if (!current.value.isPlaying)
            Center(child: IconButton.filled(
              onPressed: togglePlayback,
              style: IconButton.styleFrom(
                backgroundColor: Colors.black54,
                foregroundColor: Colors.white,
                fixedSize: const Size(62, 62),
              ),
              icon: const Icon(Icons.play_arrow_rounded, size: 38),
            )),
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: VideoProgressIndicator(
              current,
              allowScrubbing: true,
              colors: VideoProgressColors(
                playedColor: rose,
                bufferedColor: Colors.white54,
                backgroundColor: Colors.white24,
              ),
            ),
          ),
          Positioned(
            right: 5,
            top: 5,
            child: IconButton(
              onPressed: togglePlayback,
              icon: Icon(
                current.value.isPlaying
                    ? Icons.pause_circle_filled
                    : Icons.play_circle_fill,
                color: Colors.white,
                size: 32,
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class FeedCommentsSheet extends StatefulWidget {
  final String postId;
  final KuaforumFeedRepository repository;

  const FeedCommentsSheet({
    super.key,
    required this.postId,
    required this.repository,
  });

  @override
  State<FeedCommentsSheet> createState() => _FeedCommentsSheetState();
}

class _FeedCommentsSheetState extends State<FeedCommentsSheet> {
  final controller = TextEditingController();
  late Future<List<Map<String, dynamic>>> comments;
  bool sending = false;

  @override
  void initState() {
    super.initState();
    comments = widget.repository.fetchComments(widget.postId);
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> sendComment() async {
    if (sending) return;
    final text = controller.text.trim();
    if (text.isEmpty) return;
    setState(() => sending = true);
    try {
      await widget.repository.addComment(widget.postId, text);
      if (!mounted) return;
      if (controller.text.trim() == text) controller.clear();
      setState(() { comments = widget.repository.fetchComments(widget.postId); });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Yorum gönderilemedi. Bağlantını kontrol et.'), backgroundColor: wine),
      );
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
    child: Container(
      height: MediaQuery.of(context).size.height * .76,
      decoration: const BoxDecoration(
        color: cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
        child: Column(children: [
          const SizedBox(height: 11),
          Container(width: 42, height: 4, decoration: BoxDecoration(
            color: blush, borderRadius: BorderRadius.circular(8),
          )),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
            child: Row(children: [
              const Expanded(child: Text('Yorumlar', style: TextStyle(
                color: ink, fontSize: 19, fontWeight: FontWeight.w800,
              ))),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close, color: muted),
              ),
            ]),
          ),
          const Divider(height: 1, color: blush),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: comments,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: wine));
                }
                if (snapshot.hasError) {
                  return Center(child: OutlinedButton.icon(
                    icon: const Icon(Icons.refresh),
                    label: const Text('Yorumları yeniden yükle'),
                    onPressed: () => setState(() {
                      comments = widget.repository.fetchComments(widget.postId);
                    }),
                  ));
                }
                final items = snapshot.data ?? [];
                if (items.isEmpty) {
                  return const Center(child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.chat_bubble_outline, size: 38, color: rose),
                      SizedBox(height: 9),
                      Text('Henüz yorum yok', style: TextStyle(
                        color: ink, fontWeight: FontWeight.bold,
                      )),
                      SizedBox(height: 4),
                      Text('İlk yorumu sen yaz ♡', style: TextStyle(color: muted)),
                    ],
                  ));
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(color: blush, height: 18),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final date = DateTime.tryParse(item['created_at'] as String? ?? '')?.toLocal();
                    final dateText = date == null
                        ? ''
                        : '${date.day}.${date.month}.${date.year}';
                    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const CircleAvatar(
                        radius: 18,
                        backgroundColor: blush,
                        child: Icon(Icons.person, size: 19, color: wine),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(child: Text(
                              item['author_name'] as String? ?? 'Kuaförüm kullanıcısı',
                              style: const TextStyle(color: ink, fontWeight: FontWeight.w700),
                            )),
                            Text(dateText, style: const TextStyle(color: muted, fontSize: 10)),
                          ]),
                          const SizedBox(height: 4),
                          Text(item['body'] as String? ?? '',
                            style: const TextStyle(color: ink, height: 1.35)),
                        ],
                      )),
                    ]);
                  },
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 4,
                maxLength: 1000,
                decoration: InputDecoration(
                  hintText: 'Güzel bir yorum yaz...',
                  counterText: '',
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(color: blush),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(color: blush),
                  ),
                ),
              )),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: sending ? null : sendComment,
                style: IconButton.styleFrom(backgroundColor: wine, foregroundColor: Colors.white),
                icon: sending
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white,
                      ))
                    : const Icon(Icons.send_rounded),
              ),
            ]),
          ),
        ]),
      ),
    ),
  );
}

class MessagesPage extends StatefulWidget {
  const MessagesPage({super.key});
  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> {
  final repository = KuaforumMessagingRepository();
  final searchController = TextEditingController();
  late Future<List<Map<String, dynamic>>> conversations;
  Future<List<Map<String, dynamic>>>? businessResults;
  bool openingBusinessChat = false;
  late final RealtimeChannel changes;
  late final AppLifecycleListener lifecycle;
  Timer? pending;

  void scheduleRefresh() {
    if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
    pending?.cancel();
    pending = Timer(const Duration(milliseconds: 300), refresh);
  }

  @override
  void initState() {
    super.initState();
    conversations = repository.fetchConversations();
    lifecycle = AppLifecycleListener(onResume: scheduleRefresh);
    changes = db
        .channel('inbox-${identityHashCode(this)}')
        .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'messages',
            callback: (_) => scheduleRefresh())
        .subscribe();
  }

  @override
  void dispose() {
    pending?.cancel();
    lifecycle.dispose();
    db.removeChannel(changes);
    searchController.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (!mounted) return;
    final next = repository.fetchConversations();
    setState(() {
      conversations = next;
    });
    try {
      await next;
    } catch (_) {/* FutureBuilder displays retry. */}
  }

  Future<void> searchBusinesses() async {
    final query = searchController.text.trim();
    if (query.isEmpty) return;
    setState(() {
      businessResults = repository.searchBusinesses(query);
    });
  }

  Future<void> openBusinessChat(Map<String, dynamic> business) async {
    if (openingBusinessChat) return;
    setState(() => openingBusinessChat = true);
    try {
      final id =
          await repository.startBusinessConversation(business['id'] as String);
      if (!mounted) return;
      await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChatPage(
              conversationId: id,
              title: business['name'] as String? ?? 'İşletme',
              subtitle: 'İşletme',
            ),
          ));
      if (mounted) {
        setState(() {
          conversations = repository.fetchConversations();
          businessResults = null;
          searchController.clear();
        });
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('İşletmeyle sohbet başlatılamadı. Tekrar dene.'),
            backgroundColor: wine),
      );
    } finally {
      if (mounted) setState(() => openingBusinessChat = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<Map<String, dynamic>>>(
        future: conversations,
        builder: (context, snapshot) => RefreshIndicator(
          color: wine,
          onRefresh: refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
            children: [
              const Text('Mesajlar',
                  style: TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w800, color: ink)),
              const SizedBox(height: 5),
              const Text(
                  'İşletmelere veya çalışanlara doğrudan mesaj gönderebilirsin.',
                  style: TextStyle(color: muted)),
              const SizedBox(height: 14),
              const Text('İşletmeye mesaj gönder',
                  style: TextStyle(
                      color: ink, fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                    child: TextField(
                  controller: searchController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => searchBusinesses(),
                  onChanged: (_) {
                    if (businessResults != null)
                      setState(() => businessResults = null);
                  },
                  decoration: InputDecoration(
                    hintText: 'İşletme adı ara...',
                    prefixIcon: const Icon(Icons.search, color: wine),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: blush)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: blush)),
                  ),
                )),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: searchBusinesses,
                  style: IconButton.styleFrom(
                      backgroundColor: wine, foregroundColor: Colors.white),
                  icon: const Icon(Icons.search),
                ),
              ]),
              if (businessResults != null)
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: businessResults,
                  builder: (context, result) {
                    if (result.connectionState == ConnectionState.waiting) {
                      return const Padding(
                          padding: EdgeInsets.all(14),
                          child: Center(
                              child: CircularProgressIndicator(color: wine)));
                    }
                    if (result.hasError) {
                      return const Padding(
                          padding: EdgeInsets.all(12),
                          child: Text('İşletmeler aranamadı. Tekrar dene.',
                              style: TextStyle(color: wine)));
                    }
                    final items = result.data ?? [];
                    if (items.isEmpty) {
                      return const Padding(
                          padding: EdgeInsets.all(12),
                          child: Text('Bu isimle aktif işletme bulunamadı.',
                              style: TextStyle(color: muted)));
                    }
                    return Column(
                        children: items
                            .map((business) => Card(
                                  color: Colors.white,
                                  elevation: 0,
                                  margin: const EdgeInsets.only(top: 7),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      side: const BorderSide(color: blush)),
                                  child: ListTile(
                                    leading: const CircleAvatar(
                                        backgroundColor: blush,
                                        child: Icon(Icons.storefront_outlined,
                                            color: wine)),
                                    title: Text(
                                        business['name'] as String? ??
                                            'İşletme',
                                        style: const TextStyle(
                                            color: ink,
                                            fontWeight: FontWeight.bold)),
                                    subtitle: Text(
                                        business['address'] as String? ??
                                            'Doğrudan işletmeyle sohbet et',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis),
                                    trailing: const Icon(
                                        Icons.chat_bubble_outline,
                                        color: wine),
                                    onTap: openingBusinessChat
                                        ? null
                                        : () => openBusinessChat(business),
                                  ),
                                ))
                            .toList());
                  },
                ),
              const SizedBox(height: 20),
              const Text('Sohbetlerin',
                  style: TextStyle(
                      color: ink, fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              if (snapshot.connectionState == ConnectionState.waiting)
                const Padding(
                    padding: EdgeInsets.all(30),
                    child:
                        Center(child: CircularProgressIndicator(color: wine)))
              else if (snapshot.hasError)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(children: [
                    const Icon(Icons.cloud_off_outlined,
                        color: muted, size: 38),
                    const SizedBox(height: 8),
                    const Text('Mesajlar yüklenemedi.',
                        style:
                            TextStyle(color: ink, fontWeight: FontWeight.bold)),
                    TextButton(
                        onPressed: refresh, child: const Text('Tekrar dene')),
                  ]),
                )
              else if ((snapshot.data ?? []).isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24, horizontal: 12),
                  child: Column(children: [
                    Icon(Icons.forum_outlined, color: rose, size: 42),
                    SizedBox(height: 10),
                    Text('Henüz sohbetin yok',
                        style: TextStyle(
                            color: ink,
                            fontSize: 16,
                            fontWeight: FontWeight.bold)),
                    SizedBox(height: 6),
                    Text(
                        'Yukarıdan işletme arayarak doğrudan sohbet başlatabilirsin.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted, height: 1.4)),
                  ]),
                )
              else
                ...snapshot.data!.map((conversation) => Card(
                      color: Colors.white,
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 9),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: const BorderSide(color: blush)),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 5),
                        leading: CircleAvatar(
                          backgroundColor: blush,
                          child: Icon(
                              conversation['employee_id'] == null &&
                                      conversation['business_name'] !=
                                          'Doğrudan mesaj'
                                  ? Icons.storefront_outlined
                                  : Icons.person,
                              color: wine),
                        ),
                        title: Text(
                            conversation['peer_name'] as String? ?? 'Sohbet',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, color: ink)),
                        subtitle: Text(
                          '${conversation['business_name'] ?? 'İşletme'}  •  ${conversation['last_message'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                        trailing: Text(
                            messageTime(conversation['last_message_at']),
                            style: Theme.of(context).textTheme.labelSmall),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ChatPage(
                                conversationId: conversation['id'] as String,
                                title: conversation['peer_name'] as String? ??
                                    'Sohbet',
                                subtitle:
                                    conversation['business_name'] as String? ??
                                        'İşletme',
                              ),
                            )).then((_) => refresh()),
                      ),
                    )),
            ],
          ),
        ),
      );
}

class ChatPage extends StatefulWidget {
  final String conversationId;
  final String title;
  final String subtitle;

  const ChatPage({
    super.key,
    required this.conversationId,
    required this.title,
    required this.subtitle,
  });

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final repository = KuaforumMessagingRepository();
  final controller = TextEditingController();
  late Stream<List<Map<String, dynamic>>> messageStream;
  late final AppLifecycleListener lifecycle;
  bool sending = false;
  String? sendError;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(onResume: reconnect);
    startStream();
  }

  void reconnect() {
    if (mounted) setState(startStream);
  }

  void startStream() {
    messageStream = Supabase.instance.client
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', widget.conversationId)
        .order('created_at', ascending: false)
        .asyncMap((rows) async {
          if (rows.isEmpty) return <Map<String, dynamic>>[];
          final hidden = await Supabase.instance.client
              .from('message_hidden_for_me')
              .select('message_id')
              .eq('user_id', uid);
          final ids = hidden.map((r) => r['message_id']).toSet();
          return rows.where((r) => !ids.contains(r['id'])).toList();
        });
  }

  @override
  void dispose() {
    lifecycle.dispose();
    controller.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (sending) return;
    final body = controller.text.trim();
    if (body.isEmpty) return;
    setState(() {
      sending = true;
      sendError = null;
    });
    try {
      await repository.sendMessage(widget.conversationId, body);
      if (mounted && controller.text.trim() == body) controller.clear();
    } catch (_) {
      if (mounted)
        setState(
            () => sendError = 'Mesaj gönderilemedi. Bağlantını kontrol et.');
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: cream,
        appBar: AppBar(
          backgroundColor: Colors.white,
          title:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.title,
                style: const TextStyle(
                    color: wine, fontSize: 16, fontWeight: FontWeight.bold)),
            Text(widget.subtitle,
                style: const TextStyle(color: muted, fontSize: 11)),
          ]),
        ),
        body: Column(children: [
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: messageStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                      child: SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.cloud_off_outlined, color: wine),
                    const Text('Mesajlar alınamadı.'),
                    TextButton.icon(
                        onPressed: reconnect,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Tekrar dene')),
                  ])));
                }
                if (!snapshot.hasData) {
                  return const Center(
                      child: CircularProgressIndicator(color: wine));
                }
                final rows = snapshot.data!;
                if (rows.isEmpty) {
                  return const Center(
                      child: Text('Sohbet başladı. İlk mesajı sen gönder ♡',
                          style: TextStyle(color: muted)));
                }
                final userId = Supabase.instance.client.auth.currentUser?.id;
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    final mine = row['sender_id'] == userId;
                    return ChatBubble(
                        mine: mine,
                        text: row['body'] as String? ?? '',
                        timestamp: row['created_at'],
                        showDay: index == rows.length - 1 ||
                            messageDay(row['created_at']) !=
                                messageDay(rows[index + 1]['created_at']));
                  },
                );
              },
            ),
          ),
          if (sendError != null)
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text(sendError!,
                    style: const TextStyle(color: wine, fontSize: 11))),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
              color: Colors.white,
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 2000,
                    buildCounter: (context,
                            {required currentLength,
                            required isFocused,
                            required maxLength}) =>
                        currentLength < 1800
                            ? null
                            : Text('$currentLength / $maxLength'),
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => send(),
                    decoration: InputDecoration(
                      hintText: 'Mesajını yaz...',
                      filled: true,
                      fillColor: cream,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 15, vertical: 12),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide.none),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Gönder',
                  onPressed: sending ? null : send,
                  style: IconButton.styleFrom(
                      backgroundColor: wine, foregroundColor: Colors.white),
                  icon: sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.send_rounded),
                ),
              ]),
            ),
          ),
        ]),
      );
}

class SharePage extends StatefulWidget {
  final bool businessPost;
  const SharePage({super.key, this.businessPost = false});
  @override
  State<SharePage> createState() => _SharePageState();
}

class _SharePageState extends State<SharePage> {
  final caption = TextEditingController();
  final picker = ImagePicker();
  XFile? selectedMedia;
  bool isVideo = false;
  bool publishing = false;
  Future<void> chooseMedia(bool video) async {
    if (publishing) return;
    try {
      final file = video
          ? await picker.pickVideo(
              source: ImageSource.gallery,
              maxDuration: const Duration(minutes: 2),
            )
          : await picker.pickImage(
              source: ImageSource.gallery,
              imageQuality: 88,
            );
      if(file==null || !mounted)return;
      final issue = mediaProblem(file.path,await file.length(),video:video);
      if(!mounted) return;
      if(issue!=null){
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(issue)));
        return;
      }
      setState(() {
          selectedMedia = file;
          isVideo = video;
        });
    } on Exception {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Medya açılamadı. Galeri erişimini kontrol et.'),
          ),
        );
    }
  }

  @override
  void dispose() {
    caption.dispose();
    super.dispose();
  }

  Future<void> publish() async {
    if (publishing) return;
    final text = caption.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Paylaşımına kısa bir açıklama ekle.')),
      );
      return;
    }
    if (selectedMedia == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Yayınlamak için fotoğraf veya video seçmelisin.'),
        ),
      );
      return;
    }
    setState(() => publishing = true);
    try {
      await KuaforumFeedRepository().publishPost(
        mediaFile: File(selectedMedia!.path),
        caption: text,
      );
      if (!mounted) return;
      setState(() {
        caption.clear();
        selectedMedia = null;
        isVideo = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Paylaşımın yayınlandı.')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Yayınlama doğrulanamadı. Tekrar denemeden önce akışını kontrol et.',
          ),
          backgroundColor: wine,
        ),
      );
    } finally {
      if (mounted) setState(() => publishing = false);
    }
  }

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      Row(
        children: [
          const Expanded(
            child: Text(
              'Yeni Paylaşım',
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: blush,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              widget.businessPost ? 'İŞLETME' : 'ÇALIŞAN',
              style: const TextStyle(
                color: wine,
                fontWeight: FontWeight.w800,
                fontSize: 10,
                letterSpacing: 1,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 5),
      Text(
        widget.businessPost
            ? 'Salonunun güzelliklerini müşterilerinle paylaş.'
            : 'Yaptığın işleri paylaş, ilham ver ve portfolyonu büyüt.',
        style: const TextStyle(color: muted),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: blush),
          boxShadow: [
            BoxShadow(
              color: wine.withOpacity(.07),
              blurRadius: 18,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              height: 230,
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFFF4DCE2),
                    Color(0xFFD88DA2),
                    Color(0xFF8E2947),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: 14,
                    top: 14,
                    child: Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(.85),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.auto_awesome, color: wine),
                    ),
                  ),
                  Center(
                    child: selectedMedia != null && !isVideo
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: Image.file(
                              File(selectedMedia!.path),
                              width: double.infinity,
                              height: 230,
                              fit: BoxFit.cover,
                            ),
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isVideo
                                    ? Icons.videocam_rounded
                                    : Icons.add_photo_alternate_rounded,
                                size: 54,
                                color: Colors.white,
                              ),
                              const SizedBox(height: 9),
                              Text(
                                selectedMedia == null
                                    ? 'Fotoğraf veya video seç'
                                    : 'Video hazır',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'En güzel dönüşümünü burada göster ♡',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                  ),
                  Positioned(
                    left: 12,
                    bottom: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(.2),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Text(
                        'ÖN İZLEME',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: publishing ? null : () => chooseMedia(false),
                    icon: const Icon(Icons.image_outlined),
                    label: const Text('Fotoğraf'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: wine,
                      side: const BorderSide(color: blush),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: publishing ? null : () => chooseMedia(true),
                    icon: const Icon(Icons.videocam_outlined),
                    label: const Text('Video'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: wine,
                      side: const BorderSide(color: blush),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              enabled: !publishing,
              controller: caption,
              maxLines: 4,
              maxLength: 500,
              decoration: InputDecoration(
                hintText: 'Bu güzel çalışmayı anlat... ♡',
                filled: true,
                fillColor: cream,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide.none,
                ),
                prefixIcon: const Icon(Icons.edit_note, color: wine),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cream,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Row(
                children: [
                  Icon(Icons.public, color: wine),
                  SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Paylaşımın, işletmenin Keşfet görünürlüğü ve takip sistemi kurallarına göre ilgili akışlarda gösterilir.',
                      style: TextStyle(
                        color: muted,
                        fontSize: 11,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: publishing ? null : publish,
                icon: const Icon(Icons.send_rounded),
                label: Text(publishing ? 'Yayınlanıyor…' : 'Paylaşımı Yayınla'),
                style: FilledButton.styleFrom(
                  backgroundColor: wine,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      const Row(
        children: [
          Icon(Icons.lightbulb_outline, color: rose, size: 18),
          SizedBox(width: 7),
          Expanded(
            child: Text(
              'İpucu: Öncesi/sonrası fotoğrafları ve kullandığın işlemi ekleyerek daha çok kişiye ulaş.',
              style: TextStyle(color: muted, fontSize: 11),
            ),
          ),
        ],
      ),
    ],
  );
}
