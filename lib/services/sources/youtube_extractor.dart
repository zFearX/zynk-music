import 'dart:convert';
import 'package:http/http.dart' as http;

class YouTubeExtractor {
  static Future<String?> getAudioUrl(String videoId) async {
    try {
      print('[ZYNK] Pedindo áudio para o backend (Piped Proxy) para: $videoId');
      
      // ZYNK-GUARD: Chama a rota do Render que usa Piped
      final response = await http.get(
        Uri.parse('https://zynk-music.onrender.com/api/piped-audio?videoId=$videoId'),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final url = data['url'] as String?;
        if (url != null) {
          print('[ZYNK] Backend retornou URL de áudio com sucesso!');
          return url;
        }
      }
      print('[ZYNK] Backend falhou: ${response.statusCode}');
      return null;
    } catch (e) {
      print('[ZYNK] Erro ao chamar backend: $e');
      return null;
    }
  }
}