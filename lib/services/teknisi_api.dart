import '../core/api_client.dart';
import '../models/chat.dart';
import '../models/layanan.dart' show asInt;
import '../models/teknisi.dart';
import 'auth_service.dart';

/// Endpoint aplikasi teknisi.
class TeknisiApi {
  TeknisiApi._();
  static final TeknisiApi instance = TeknisiApi._();

  ApiClient get _api => AuthService.instance.api;

  Future<TechHome> home() async => TechHome.fromJson(await _api.get('/technician/home'));

  Future<String> setAvailability(bool available) async {
    final res = await _api.post('/technician/availability', {'available': available});
    return (res['message'] as String?) ?? '';
  }

  Future<void> updateLocation(double lat, double lng) async {
    await _api.post('/technician/location', {'lat': lat, 'lng': lng});
  }

  Future<TechJob> job(String code) async {
    final res = await _api.get('/technician/jobs/$code');
    return TechJob.fromJson(res['job'] as Map<String, dynamic>);
  }

  Future<void> depart(String code) async {
    await _api.post('/technician/jobs/$code/depart', {});
  }

  Future<void> arrive(String code) async {
    await _api.post('/technician/jobs/$code/arrive', {});
  }

  Future<void> finish(
    String code, {
    required String diagnosis,
    required String action,
    required List<String> checks,
    required List<TechPart> parts,
  }) async {
    await _api.post('/technician/jobs/$code/finish', {
      'diagnosis': diagnosis.trim(),
      'action_taken': action.trim(),
      'checks': checks,
      'parts': parts.map((p) => p.toJson()).toList(),
    });
  }

  Future<String> confirmCash(String code) async {
    final res = await _api.post('/technician/jobs/$code/confirm-cash', {});
    return (res['message'] as String?) ?? '';
  }

  Future<TechHistory> history({DateTime? from, DateTime? to}) async {
    String f(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final q = [
      if (from != null) 'from=${f(from)}',
      if (to != null) 'to=${f(to)}',
    ].join('&');
    return TechHistory.fromJson(await _api.get('/technician/history${q.isEmpty ? '' : '?$q'}'));
  }

  Future<TechAccount> account() async =>
      TechAccount.fromJson(await _api.get('/technician/account'));

  // ---- Chat dengan pelanggan ----
  Future<int> openJobChat(String code) async {
    final res = await _api.post('/technician/jobs/$code/chat', {});
    return asInt(res['conversation_id']);
  }

  Future<ConversationDetail> conversation(int id) async =>
      ConversationDetail.fromJson(await _api.get('/technician/conversations/$id'));

  Future<ChatMessage> sendMessage(int id, String body) async {
    final res = await _api.post('/technician/conversations/$id/messages', {'body': body});
    return ChatMessage.fromJson(res['message'] as Map<String, dynamic>);
  }
}
