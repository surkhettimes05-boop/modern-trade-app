import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_theme.dart';
import '../core/app_config.dart';

enum InfoType { help, privacy, terms }

class InfoScreen extends StatelessWidget {
  const InfoScreen({super.key, required this.type});
  final InfoType type;

  @override
  Widget build(BuildContext context) {
    final (title, intro, sections) = switch (type) {
      InfoType.help => (
          'Help and FAQ',
          'Quick answers about PASALHO.',
          const [
            (
              'Can I place an order?',
              'Online orders are not open yet. Published information is available to explore, and prices and availability may change before opening.'
            ),
            (
              'Is delivery or pickup available?',
              'Delivery areas, pickup arrangements, and opening details will be confirmed before ordering begins.'
            ),
            (
              'How can I join?',
              'Free founding membership registration is available through the link on the home screen.'
            ),
            (
              'How does payment work?',
              'No payment or order is accepted in this app during pre-launch.'
            ),
          ],
        ),
      InfoType.privacy => (
          'Privacy policy',
          'PASALHO privacy information for this app is being reviewed.',
          const [
            (
              'Current policy',
              'An approved privacy policy has not been configured in this build. The founding membership form opens on Tally, where you can review its information before submitting.'
            ),
          ],
        ),
      InfoType.terms => (
          'Terms and conditions',
          'PASALHO ordering terms are being reviewed.',
          const [
            (
              'Online ordering',
              'Online orders are not open. An approved terms document must be configured before customer checkout is enabled.'
            ),
          ],
        ),
    };
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                ),
          ),
          const SizedBox(height: 8),
          Text(intro,
              style: const TextStyle(color: AppColors.muted, height: 1.5)),
          const SizedBox(height: 24),
          ...sections.map(
            (section) => Padding(
              padding: const EdgeInsets.only(bottom: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(section.$1,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 7),
                  Text(section.$2,
                      style:
                          const TextStyle(color: AppColors.muted, height: 1.6)),
                ],
              ),
            ),
          ),
          if (type == InfoType.help && AppConfig.supportPhone.isNotEmpty) ...[
            const Divider(),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () => launchUrl(Uri.parse(
                  'https://wa.me/${AppConfig.supportPhone.replaceAll(RegExp(r'\D'), '')}')),
              icon: const Icon(Icons.chat_outlined),
              label: Text('WhatsApp ${AppConfig.supportPhone}'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () =>
                  launchUrl(Uri.parse('tel:${AppConfig.supportPhone}')),
              icon: const Icon(Icons.call_outlined),
              label: Text('Call ${AppConfig.supportPhone}'),
            ),
          ],
          if (type == InfoType.privacy && AppConfig.privacyUrl.isNotEmpty)
            TextButton.icon(
                onPressed: () => launchUrl(Uri.parse(AppConfig.privacyUrl)),
                icon: const Icon(Icons.open_in_new),
                label: const Text('View current privacy policy')),
          if (type == InfoType.terms && AppConfig.termsUrl.isNotEmpty)
            TextButton.icon(
                onPressed: () => launchUrl(Uri.parse(AppConfig.termsUrl)),
                icon: const Icon(Icons.open_in_new),
                label: const Text('View current terms')),
        ],
      ),
    );
  }
}
