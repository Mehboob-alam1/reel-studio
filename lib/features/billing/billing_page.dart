import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import 'billing_client.dart';
import 'paddle_checkout.dart';

class BillingPage extends StatefulWidget {
  const BillingPage({super.key});

  @override
  State<BillingPage> createState() => _BillingPageState();
}

class _BillingPageState extends State<BillingPage> {
  Map<String, dynamic>? me;
  Map<String, dynamic>? plans;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<BillingClient> _client() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    return BillingClient(apiBase: apiBase, authToken: token);
  }

  Future<void> _load() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final client = await _client();
      final status = await client.me();
      final catalog = await client.plans();
      if (!mounted) return;
      setState(() {
        me = status;
        plans = catalog;
      });
    } catch (err) {
      if (mounted) setState(() => error = '$err');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _upgrade() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (!kIsWeb) {
        throw Exception(
          'On iOS and Android, paid plans use the store in-app purchase. '
          'Store billing is not configured in this build.',
        );
      }
      final client = await _client();
      final config = await client.checkout();
      if (config['ready'] != true) {
        throw Exception(config['note'] ?? 'Web checkout is not configured.');
      }
      final user = FirebaseAuth.instance.currentUser;
      await openPaddleCheckout(
        clientToken: config['clientToken'] as String,
        priceId: config['priceId'] as String,
        sandbox: config['sandbox'] == true,
        uid: user?.uid ?? '',
        email: user?.email,
      );
    } catch (err) {
      if (mounted) setState(() => error = '$err');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _portal() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (!kIsWeb) {
        throw Exception(
          'Manage a store subscription in the App Store or Google Play.',
        );
      }
      final client = await _client();
      final result = await client.portal();
      final url = result['url'] as String?;
      if (url == null) throw Exception('No portal link was returned.');
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (err) {
      if (mounted) setState(() => error = '$err');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = (plans?['items'] as List?) ?? const [];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Plans'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(error!, style: const TextStyle(color: Colors.redAccent)),
            ),
          Text('Current plan: ${me?['planName'] ?? '…'}'),
          const SizedBox(height: 8),
          Text(
            me?['limitsSet'] == true
                ? 'Credits left: ${me?['credits']}'
                : 'Credit limits are not set. The server is not deducting credits.',
          ),
          const SizedBox(height: 8),
          Text(plans?['note'] as String? ?? ''),
          const SizedBox(height: 16),
          for (final item in items)
            Card(
              child: ListTile(
                title: Text('${(item as Map)['name']}'),
                subtitle: Text(
                  item['limitsSet'] == true
                      ? '${item['monthlyCredits']} credits each month'
                      : 'Monthly credits are not set',
                ),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : _upgrade,
            child: Text(kIsWeb ? 'Upgrade on the web' : 'Upgrade in the store'),
          ),
          TextButton(
            onPressed: busy ? null : _portal,
            child: const Text('Manage billing'),
          ),
        ],
      ),
    );
  }
}
