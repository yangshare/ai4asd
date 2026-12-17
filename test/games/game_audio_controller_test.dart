import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:audioplayers/audioplayers.dart';

import 'package:ai4asd/features/games/core/assets/game_asset_resolver.dart';
import 'package:ai4asd/features/games/core/audio/audioplayers_game_audio.dart';

import '../support/game_test_support.dart';

void main() {
  late Directory dir;
  late ManualGameScheduler scheduler;
  late FakeGameAudioBackend backend;
  late AudioplayersGameAudio audio;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ai4asd_audio_');
    scheduler = ManualGameScheduler();
    backend = FakeGameAudioBackend();
    audio = AudioplayersGameAudio(
      resolver: GameAssetResolver(gamesDir: dir),
      scheduler: scheduler,
      backend: backend,
    );
  });

  tearDown(() {
    scheduler.dispose();
    dir.deleteSync(recursive: true);
  });

  List<String> playedKeys([String? channel]) => backend.played
      .where((e) => channel == null || e['channel'] == channel)
      .map((e) => e['key'] as String)
      .toList();

  test('语音排队不打断且按顺序播放', () async {
    final first = audio.playVoice('voice_a.wav');
    final second = audio.playVoice('voice_b.wav');
    await flush();
    expect(playedKeys('voice'), ['games/common/voice/voice_a.wav']);
    backend.complete('voice');
    await flush();
    expect(playedKeys('voice'), [
      'games/common/voice/voice_a.wav',
      'games/common/voice/voice_b.wav',
    ]);
    backend.complete('voice');
    await flush();
    await first;
    await second;
    expect(backend.stopped, isEmpty);
  });

  test('interrupt 清空队列并立即播新语音', () async {
    final first = audio.playVoice('voice_a.wav');
    final second = audio.playVoice('voice_b.wav');
    await flush();
    final third = audio.playVoice('voice_c.wav', interrupt: true);
    await flush();
    expect(backend.stopped, contains('voice'));
    expect(playedKeys('voice').last, 'games/common/voice/voice_c.wav');
    expect(playedKeys('voice'), isNot(contains('games/common/voice/voice_b.wav')));
    await first;
    await second;
    backend.complete('voice');
    await flush();
    await third;
  });

  test('同音效 300ms 去重且 bypassDedupe 可绕过', () async {
    await audio.playSfx('sfx_a.wav');
    await audio.playSfx('sfx_a.wav');
    expect(playedKeys('sfx').length, 1);
    scheduler.advance(const Duration(milliseconds: 299));
    await audio.playSfx('sfx_a.wav');
    expect(playedKeys('sfx').length, 1);
    scheduler.advance(const Duration(milliseconds: 1));
    await audio.playSfx('sfx_a.wav');
    expect(playedKeys('sfx').length, 2);
    await audio.playSfx('sfx_a.wav', bypassDedupe: true);
    expect(playedKeys('sfx').length, 3);
    await audio.replayLastSfx();
    expect(playedKeys('sfx').length, 4);
  });

  test('音量默认 70 映射 0.70，奖励曲跟随语音音量', () async {
    final pending = audio.playVoice('voice_a.wav');
    await flush();
    expect(backend.played.first['volume'], closeTo(0.70, 0.0001));
    backend.complete('voice');
    await flush();
    await pending;
    await audio.playReward('sfx_reward_jingle.wav');
    final reward = backend.played.firstWhere((e) => e['channel'] == 'reward');
    expect(reward['volume'], closeTo(0.70, 0.0001));
    audio.setVoiceVolume(50);
    await flush();
    expect(
      backend.volumeCalls.map((e) => '${e['channel']}:${e['volume']}'),
      containsAll(['voice:0.5', 'reward:0.5']),
    );
    final pending2 = audio.playVoice('voice_b.wav');
    await flush();
    expect(backend.played.last['volume'], closeTo(0.50, 0.0001));
    backend.complete('voice');
    await flush();
    await pending2;
  });

  test('缺失音频静默完成并写 manifest_missing.log', () async {
    backend.failAll = true;
    await audio.playVoice('voice_missing.wav');
    await audio.playVoiceSegment('g5/songs/star_l01.wav', startMs: 0, endMs: 500);
    await audio.playSfx('sfx_missing.wav');
    await audio.playReward('sfx_reward_jingle.wav');
    final log = File('${dir.path}/manifest_missing.log').readAsStringSync();
    expect(log, contains('缺失素材: voice_missing.wav'));
    expect(log, contains('缺失素材: g5/songs/star_l01.wav'));
    expect(log, contains('缺失素材: sfx_missing.wav'));
    expect(log, contains('缺失素材: sfx_reward_jingle.wav'));
  });

  test('playVoiceSegment 按毫秒区间起播并在 endMs 暂停', () async {
    var done = false;
    final seg = audio
        .playVoiceSegment('g5/songs/star_l01.wav', startMs: 100, endMs: 500)
        .then((_) => done = true);
    await flush();
    expect(backend.played.single['position'], const Duration(milliseconds: 100));
    scheduler.advance(const Duration(milliseconds: 399));
    await flush();
    expect(done, isFalse);
    scheduler.advance(const Duration(milliseconds: 1));
    await flush();
    expect(done, isTrue);
    expect(backend.paused, contains('voice'));
    await seg;
  });

  test('playVoiceSegment endMs 为空时以自然播放完成', () async {
    var done = false;
    final seg = audio
        .playVoiceSegment('g5/songs/star_l01.wav', startMs: 0)
        .then((_) => done = true);
    await flush();
    expect(done, isFalse);
    backend.complete('voice');
    await flush();
    expect(done, isTrue);
    await seg;
  });

  test('stopVoice 让未完成 Future 正常结束并清空队列', () async {
    final first = audio.playVoice('voice_a.wav');
    final second = audio.playVoice('voice_b.wav');
    await flush();
    audio.stopVoice();
    await first;
    await second;
    expect(backend.stopped, contains('voice'));
    expect(playedKeys('voice'), ['games/common/voice/voice_a.wav']);
  });

  test('replayLastVoice 重播最近语音', () async {
    final first = audio.playVoice('voice_a.wav');
    await flush();
    backend.complete('voice');
    await flush();
    await first;
    audio.replayLastVoice();
    await flush();
    expect(playedKeys('voice'), [
      'games/common/voice/voice_a.wav',
      'games/common/voice/voice_a.wav',
    ]);
    backend.complete('voice');
    await flush();
  });

  test('游戏三通道使用不申请音频焦点的上下文，避免互相抢占暂停', () {
    final ctx = buildGameAudioContext();
    expect(ctx.android.audioFocus, AndroidAudioFocus.none);
  });

  test('setSfxEnabled(false) 静默音效', () async {
    audio.setSfxEnabled(false);
    await audio.playSfx('sfx_a.wav');
    expect(playedKeys('sfx'), isEmpty);
    audio.setSfxEnabled(true);
    await audio.playSfx('sfx_a.wav');
    expect(playedKeys('sfx').length, 1);
  });

  test('分段播放期间 playVoice 排队等待，分段结束后恢复正常播放', () async {
    var segDone = false;
    final seg = audio
        .playVoiceSegment('g5/songs/star_l01.wav', startMs: 0)
        .then((_) => segDone = true);
    await flush();
    final voice = audio.playVoice('voice_a.wav');
    await flush();
    expect(playedKeys('voice'), ['games/g5/songs/star_l01.wav']);
    expect(segDone, isFalse);
    backend.complete('voice');
    await flush();
    expect(segDone, isTrue);
    expect(playedKeys('voice'), [
      'games/g5/songs/star_l01.wav',
      'games/common/voice/voice_a.wav',
    ]);
    backend.complete('voice');
    await flush();
    await seg;
    await voice;
    final next = audio.playVoice('voice_b.wav');
    await flush();
    expect(playedKeys('voice').last, 'games/common/voice/voice_b.wav');
    backend.complete('voice');
    await flush();
    await next;
  });

  test('playVoiceSegment 定时按 playbackRate 换算（倍速）', () async {
    var done = false;
    final seg = audio
        .playVoiceSegment(
          'g5/songs/star_l01.wav',
          startMs: 100,
          endMs: 500,
          playbackRate: 2.0,
        )
        .then((_) => done = true);
    await flush();
    expect(backend.lastRate['voice'], 2.0);
    expect(backend.played.single['rate'], 2.0);
    scheduler.advance(const Duration(milliseconds: 199));
    await flush();
    expect(done, isFalse);
    scheduler.advance(const Duration(milliseconds: 1));
    await flush();
    expect(done, isTrue);
    expect(backend.paused, contains('voice'));
    await seg;
  });

  test('playVoiceSegment 定时按 playbackRate 换算（半速）', () async {
    var done = false;
    final seg = audio
        .playVoiceSegment(
          'g5/songs/star_l01.wav',
          startMs: 100,
          endMs: 500,
          playbackRate: 0.5,
        )
        .then((_) => done = true);
    await flush();
    scheduler.advance(const Duration(milliseconds: 799));
    await flush();
    expect(done, isFalse);
    scheduler.advance(const Duration(milliseconds: 1));
    await flush();
    expect(done, isTrue);
    expect(backend.paused, contains('voice'));
    await seg;
  });

  test('onStarted 在当前语音真正开始时回报其时长（含队列）', () async {
    backend.durationValue = const Duration(seconds: 4);
    final started = <Duration?>[];
    final first = audio.playVoice('voice_a.wav', onStarted: started.add);
    final second = audio.playVoice('voice_b.wav', onStarted: started.add);
    await flush();
    expect(started, [const Duration(seconds: 4)]);
    expect(audio.lastVoiceDuration, const Duration(seconds: 4));
    backend.complete('voice');
    await flush();
    expect(started.length, 2);
    expect(started.last, const Duration(seconds: 4));
    backend.complete('voice');
    await flush();
    await first;
    await second;
  });

  test('旧语音异步 play 返回后不会停止新语音', () async {
    const keyA = 'games/common/voice/voice_a.wav';
    const keyC = 'games/common/voice/voice_c.wav';
    final gateA = Completer<void>();
    backend.playGates[keyA] = gateA;
    final first = audio.playVoice('voice_a.wav');
    await flush();
    final third = audio.playVoice('voice_c.wav', interrupt: true);
    await flush();
    expect(playedKeys('voice'), [keyC]);
    expect(backend.stopped, ['voice']);
    gateA.complete();
    await flush();
    await first;
    expect(playedKeys('voice'), [keyC, keyA]);
    expect(backend.stopped, ['voice']);
    backend.complete('voice');
    await flush();
    await third;
  });
}
