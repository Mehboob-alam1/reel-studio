import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class ReelTemplate {
  const ReelTemplate({
    required this.id,
    required this.name,
    required this.niche,
    required this.style,
    required this.scriptPrompt,
    required this.scriptStructure,
    required this.artStylePrompt,
    required this.voice,
    required this.captionStyle,
    required this.musicMood,
    required this.pacingSeconds,
    required this.transition,
    required this.motion,
    required this.aspectRatio,
    required this.enabled,
    required this.sampleReady,
  });

  final String id;
  final String name;
  final String niche;
  final String style;
  final String scriptPrompt;
  final String scriptStructure;
  final String artStylePrompt;
  final String voice;
  final String captionStyle;
  final String musicMood;
  final double pacingSeconds;
  final String transition;
  final String motion;
  final String aspectRatio;
  final bool enabled;
  final bool sampleReady;

  factory ReelTemplate.fromDoc(String id, Map<String, dynamic> data) {
    return ReelTemplate(
      id: id,
      name: data['name'] as String? ?? id,
      niche: data['niche'] as String? ?? '',
      style: data['style'] as String? ?? '',
      scriptPrompt: data['scriptPrompt'] as String? ?? '',
      scriptStructure: data['scriptStructure'] as String? ?? '',
      artStylePrompt: data['artStylePrompt'] as String? ?? '',
      voice: data['voice'] as String? ?? '',
      captionStyle: data['captionStyle'] as String? ?? 'highlight',
      musicMood: data['musicMood'] as String? ?? '',
      pacingSeconds: (data['pacingSeconds'] as num?)?.toDouble() ?? 4,
      transition: data['transition'] as String? ?? 'cut',
      motion: data['motion'] as String? ?? 'none',
      aspectRatio: data['aspectRatio'] as String? ?? '9:16',
      enabled: data['enabled'] as bool? ?? true,
      sampleReady: data['sampleReady'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'niche': niche,
        'style': style,
        'scriptPrompt': scriptPrompt,
        'scriptStructure': scriptStructure,
        'artStylePrompt': artStylePrompt,
        'voice': voice,
        'captionStyle': captionStyle,
        'musicMood': musicMood,
        'pacingSeconds': pacingSeconds,
        'transition': transition,
        'motion': motion,
        'aspectRatio': aspectRatio,
        'enabled': enabled,
        'sampleReady': sampleReady,
      };
}

class TemplateStore {
  TemplateStore({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  CollectionReference<Map<String, dynamic>> get _templates =>
      _firestore.collection('templates');

  Stream<List<ReelTemplate>> watchEnabled() {
    return _templates.where('enabled', isEqualTo: true).snapshots().map((snap) {
      final items = [
        for (final doc in snap.docs) ReelTemplate.fromDoc(doc.id, doc.data()),
      ];
      items.sort((a, b) {
        final niche = a.niche.compareTo(b.niche);
        return niche != 0 ? niche : a.name.compareTo(b.name);
      });
      return items;
    });
  }

  Stream<List<ReelTemplate>> watchAll() {
    return _templates.snapshots().map((snap) {
      final items = [
        for (final doc in snap.docs) ReelTemplate.fromDoc(doc.id, doc.data()),
      ];
      items.sort((a, b) => a.name.compareTo(b.name));
      return items;
    });
  }

  Future<List<ReelTemplate>> loadEnabled({
    required String apiBase,
    String? authToken,
  }) async {
    final headers = <String, String>{};
    if (authToken != null && authToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $authToken';
    }
    final response = await http.get(
      Uri.parse('$apiBase/templates'),
      headers: headers,
    );
    if (response.statusCode != 200) {
      throw Exception(response.body);
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final items = [
      for (final item in (body['items'] as List? ?? const []))
        ReelTemplate.fromDoc(
          (item as Map)['id'] as String? ?? '',
          Map<String, dynamic>.from(item),
        ),
    ];
    items.sort((a, b) {
      final niche = a.niche.compareTo(b.niche);
      return niche != 0 ? niche : a.name.compareTo(b.name);
    });
    return items;
  }

  Future<ReelTemplate?> getById(String id) async {
    final doc = await _templates.doc(id).get();
    final data = doc.data();
    if (!doc.exists || data == null) return null;
    return ReelTemplate.fromDoc(doc.id, data);
  }

  Future<bool> isAdmin() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    final doc = await _firestore.collection('users').doc(user.uid).get();
    return doc.data()?['admin'] == true;
  }

  Future<void> save(ReelTemplate template) {
    return _templates.doc(template.id).set(template.toMap());
  }

  Future<void> setEnabled(String id, bool enabled) {
    return _templates.doc(id).update({'enabled': enabled});
  }
}
