import 'package:ai4asd/core/audio/audio_service.dart';

/// 记录音频调用的假实现（断言指令音 / 题干音 / 词音 / 正误音 / 表扬 / 停音）。
class FakeAudio implements AudioService {
  final List<List<String?>> questions = [];
  int correct = 0;
  int incorrect = 0;
  int praise = 0;
  /// 每次 playPraise 收到的候选池（断言按题型选池）。
  final List<List<String?>> praisePools = [];
  int stopQuestionCalls = 0;

  @override
  Future<void> playQuestion(List<String?> assetPaths) async =>
      questions.add(assetPaths);
  @override
  Future<void> playCorrect(String? assetPath) async => correct++;
  @override
  Future<void> playIncorrect(String? assetPath) async => incorrect++;
  @override
  Future<void> playPraise(List<String?> assetPaths) async {
    praise++;
    praisePools.add(assetPaths);
  }
  @override
  Future<void> playBgm(String? assetPath) async {}
  @override
  Future<void> stopBgm() async {}
  @override
  Future<void> stopQuestion() async => stopQuestionCalls++;
  @override
  Future<void> playApplause(String? assetPath) async {}
  @override
  Future<void> playClick(String? assetPath) async {}
  @override
  Future<void> pauseAll() async {}
  @override
  Future<void> resumeAll() async {}
  @override
  Future<void> disposeAll() async {}
}
