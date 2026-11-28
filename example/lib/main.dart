import 'dart:convert';
import 'dart:ui' as ui;

import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:feeddesk_revenuecat/feeddesk_revenuecat.dart';
import 'package:flutter/material.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

const _key = String.fromEnvironment('FEEDDESK_KEY', defaultValue: 'pk_demo');
const _revenueCatKey = String.fromEnvironment('REVENUECAT_KEY');
const _api = String.fromEnvironment(
  'FEEDDESK_API',
  defaultValue: 'http://localhost:17430',
);

Future<void> main() async {
  await FeedDesk.init(
    key: _key,
    apiUrl: _api,
    attachmentPicker: (_) => _sampleImage(),
    onOpenLink: (uri) => debugPrint('FeedDesk link: $uri'),
    onOfferTapped: _demoOfferHandler,
  );
  if (_revenueCatKey.isNotEmpty) {
    await Purchases.configure(PurchasesConfiguration(_revenueCatKey));
    await FeedDeskRevenueCat.attach();
  }
  FeedDesk.enableShakeToOpen(true);
  runApp(const FeedDeskScope(showLauncher: false, child: ExampleApp()));
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FeedDesk Örnek',
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF14213D),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: const Color(0xFF14213D),
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      navigatorObservers: [FeedDeskNavigatorObserver()],
      initialRoute: HomeScreen.routeName,
      routes: {
        HomeScreen.routeName: (_) => const HomeScreen(),
        PaymentScreen.routeName: (_) => const PaymentScreen(),
        SettingsScreen.routeName: (_) => const SettingsScreen(),
      },
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static const routeName = 'HomeScreen';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('FeedDesk Örnek'),
        actions: [
          ValueListenableBuilder<int>(
            valueListenable: FeedDesk.unreadCount,
            builder: (context, count, _) => IconButton(
              tooltip: 'Gelen kutusu',
              icon: Badge(
                isLabelVisible: count > 0,
                label: Text('$count'),
                child: const Icon(Icons.notifications_outlined),
              ),
              onPressed: FeedDesk.refreshInbox,
            ),
          ),
        ],
      ),
      floatingActionButton: const FeedDeskLauncher(),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('API: $_api', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 16),
          _ActionButton(
            icon: Icons.feedback_outlined,
            label: 'Geri bildirim aç',
            onPressed: FeedDesk.show,
          ),
          _ActionButton(
            icon: Icons.bug_report_outlined,
            label: 'Hata bildir',
            onPressed: () => FeedDesk.show(type: FeedbackType.bug),
          ),
          _ActionButton(
            icon: Icons.how_to_vote_outlined,
            label: 'İstek panosu',
            onPressed: () => FeedDesk.show(tab: FeedDeskTab.board),
          ),
          _ActionButton(
            icon: Icons.map_outlined,
            label: 'Yol haritası',
            onPressed: () => FeedDesk.show(tab: FeedDeskTab.roadmap),
          ),
          _ActionButton(
            icon: Icons.campaign_outlined,
            label: 'Yenilikler',
            onPressed: () => FeedDesk.show(tab: FeedDeskTab.changelog),
          ),
          _ActionButton(
            icon: Icons.filter_1_outlined,
            label: 'Yalnızca yol haritası (exclusive)',
            onPressed: () =>
                FeedDesk.show(tab: FeedDeskTab.roadmap, exclusive: true),
          ),
          _ActionButton(
            icon: Icons.filter_2_outlined,
            label: 'Yalnızca sohbet + geri bildirim',
            onPressed: () => FeedDesk.show(
              tabs: const [FeedDeskTab.chat, FeedDeskTab.feedback],
            ),
          ),
          _ActionButton(
            icon: Icons.forum_outlined,
            label: 'Bize yaz (sohbet)',
            onPressed: FeedDesk.openChat,
          ),
          _ActionButton(
            icon: Icons.notifications_active_outlined,
            label: 'Bildirime dokunmayı taklit et (FCM)',
            onPressed: () {
              final handled = FeedDesk.handleNotification({
                'feeddesk': jsonEncode({
                  'type': 'changelog',
                  'id': 'latest',
                  'deepLink': 'feeddesk://changelog/latest',
                }),
              });
              _snack(
                context,
                handled ? 'Bildirim açıldı' : 'FeedDesk bildirimi değil',
              );
            },
          ),
          _ActionButton(
            icon: Icons.link,
            label: 'Deep link aç (feeddesk://chat)',
            onPressed: () =>
                FeedDesk.handleDeepLink(Uri.parse('feeddesk://chat')),
          ),
          _ActionButton(
            icon: Icons.phonelink_ring_outlined,
            label: 'Örnek push token kaydet',
            onPressed: () async {
              await FeedDesk.setPushToken(
                'example-simulator-token-0123456789abcdef',
                sandbox: true,
              );
              if (context.mounted) _snack(context, 'Push token gönderildi');
            },
          ),
          const Card(
            margin: EdgeInsets.only(bottom: 8),
            child: FeedDeskMarketingOptInTile(),
          ),
          _ActionButton(
            icon: Icons.person_outline,
            label: 'Kullanıcıyı tanıt (identify)',
            onPressed: () {
              FeedDesk.identify(
                'demo-user-1',
                email: 'demo@example.com',
                name: 'Demo Kullanıcı',
                traits: {'plan': 'pro'},
              );
              _snack(context, 'identify gönderildi');
            },
          ),
          _ActionButton(
            icon: Icons.notes_outlined,
            label: 'Log ekle',
            onPressed: () {
              FeedDesk.log('Ödeme formu açıldı', FeedDeskLogLevel.info);
              FeedDesk.log('Kart doğrulama zaman aşımı', FeedDeskLogLevel.warn);
              _snack(context, 'İki log eklendi');
            },
          ),
          _ActionButton(
            icon: Icons.touch_app_outlined,
            label: 'Olay izle (track)',
            onPressed: () {
              FeedDesk.track('checkout_started', {'items': 3});
              _snack(context, 'checkout_started izlendi');
            },
          ),
          _ActionButton(
            icon: Icons.cloud_outlined,
            label: 'Ağ isteği gönder',
            onPressed: () async {
              final client = FeedDeskHttpClient();
              try {
                await client.get(Uri.parse('$_api/?q=ornek'));
              } catch (_) {
              } finally {
                client.close();
              }
              if (context.mounted) _snack(context, 'Ağ isteği kaydedildi');
            },
          ),
          _ActionButton(
            icon: Icons.logout,
            label: 'Oturumu sıfırla (reset)',
            onPressed: () async {
              await FeedDesk.reset();
              if (context.mounted) _snack(context, 'Kimlik sıfırlandı');
            },
          ),
          const Divider(height: 32),
          _ActionButton(
            icon: Icons.settings_outlined,
            label: 'Ayarlar (destek bölümü)',
            onPressed: () =>
                Navigator.of(context).pushNamed(SettingsScreen.routeName),
          ),
          _ActionButton(
            icon: Icons.payment,
            label: 'Ödeme ekranına git',
            onPressed: () =>
                Navigator.of(context).pushNamed(PaymentScreen.routeName),
          ),
          const SizedBox(height: 16),
          const Text(
            'İpucu: Telefonu sallayarak da geri bildirim açabilirsiniz.',
          ),
        ],
      ),
    );
  }

  static void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

Future<FeedDeskOfferResult> _demoOfferHandler(String offeringId) async {
  debugPrint('FeedDesk offer tapped: $offeringId');
  return FeedDeskOfferResult.cancelled;
}

Future<FeedDeskAttachment?> _sampleImage() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const size = Size(480, 320);
  canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF14213D));
  canvas.drawCircle(
    const Offset(240, 160),
    90,
    Paint()..color = const Color(0xFFFF6B4A),
  );
  final image = await recorder.endRecording().toImage(
    size.width.toInt(),
    size.height.toInt(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  if (data == null) return null;
  return FeedDeskAttachment(
    bytes: data.buffer.asUint8List(),
    fileName: 'ornek.png',
  );
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const routeName = 'SettingsScreen';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: ListView(
        children: const [
          SwitchListTile(
            title: Text('Bildirimler'),
            value: true,
            onChanged: null,
          ),
          Divider(),
          FeedDeskSupportSection(),
          Divider(),
          FeedDeskSupportSection(
            title: 'Hızlı yardım',
            tabs: [FeedDeskTab.chat, FeedDeskTab.feedback],
            showDescriptions: false,
          ),
          Divider(),
          FeedDeskMarketingOptInTile(),
        ],
      ),
    );
  }
}

class PaymentScreen extends StatelessWidget {
  const PaymentScreen({super.key});

  static const routeName = 'PaymentScreen';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ödeme')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TextField(
              decoration: InputDecoration(
                labelText: 'Kart numarası',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                FeedDesk.log(
                  'Kaydet butonu yanıt vermedi',
                  FeedDeskLogLevel.error,
                );
                FeedDesk.track('payment_failed', {'reason': 'timeout'});
              },
              child: const Text('Kaydet'),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              icon: const Icon(Icons.bug_report_outlined),
              label: const Text('Bu ekranla ilgili hata bildir'),
              onPressed: () => FeedDesk.show(type: FeedbackType.bug),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OutlinedButton.icon(
        icon: Icon(icon),
        label: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(label),
        ),
        onPressed: onPressed,
      ),
    );
  }
}
