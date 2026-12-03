#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
war_audio.py —— 丁果游戏 .war 音频 -> WAV

格式 (逆向结果):
    裸数据, 无文件头; 4bit IMA/DVI ADPCM, 单声道, VBR 帧间连续(不重置 step index)。
    判定依据:
      1. 二进制 0x38ed8 处存在完整 89 项 IMA step table (int32);
      2. 每个 .war 的 nibble 直方图呈 IMA 典型分布 (0~3 与 8~11 高频, 12~15 极低);
      3. 解码后包络有明显起音/衰减, 是真实音频而非噪声。
    采样率不在文件里, 由引擎固定: 音效对象构造时写入 0x3E80 = 16000
    (0x80A0DBA8), 输出设备按 8000Hz/16bit/mono 打开, 混音时 2:1 抽取,
    听感仍是 16000 的音高与时长, 所以 WAV 按 16000 写。--rate 可改。

用法:
    python war_audio.py extracted/res/pak_0x250000 -o extracted/wav
    python war_audio.py a.war -o a.wav --rate 11025
    python war_audio.py a.war --mode pcm16      # 对照: 当 16bit PCM 试听(实为噪声)
"""

import argparse
import os
import struct
import wave

IMA_INDEX = [-1, -1, -1, -1, 2, 4, 6, 8] * 16
IMA_STEP = [
    7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31,
    34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143,
    157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658,
    724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024,
    3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899,
    15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767]


def ima_decode(data):
    """4bit IMA ADPCM -> list[int16]"""
    out = []
    idx = 0
    pred = 0
    for byte in data:
        for nib in (byte & 0x0f, byte >> 4):
            step = IMA_STEP[idx]
            diff = step >> 3
            if nib & 1:
                diff += step >> 2
            if nib & 2:
                diff += step >> 1
            if nib & 4:
                diff += step
            pred += -diff if (nib & 8) else diff
            if pred > 32767:
                pred = 32767
            elif pred < -32768:
                pred = -32768
            idx += IMA_INDEX[nib]
            if idx < 0:
                idx = 0
            elif idx > 88:
                idx = 88
            out.append(pred)
    return out


def convert(data, mode='ima4'):
    if mode == 'ima4':
        return ima_decode(data)
    if mode == 'pcm8':
        return [(b - 128) << 8 for b in data]
    if mode == 'pcm16':
        n = len(data) // 2 * 2
        return list(struct.unpack_from('<%dh' % (n // 2), data, 0))
    raise ValueError('未知 mode: %s' % mode)


def write_wav(path, samples, rate):
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(struct.pack('<%dh' % len(samples), *samples))


def main(argv=None):
    ap = argparse.ArgumentParser(description='.war -> WAV (IMA ADPCM 4bit mono)')
    ap.add_argument('input')
    ap.add_argument('-o', '--output', default='extracted/wav')
    ap.add_argument('--rate', type=int, default=16000)
    ap.add_argument('--mode', default='ima4', choices=['ima4', 'pcm8', 'pcm16'])
    args = ap.parse_args(argv)

    if os.path.isfile(args.input):
        files = [args.input]
        is_dir = False
    else:
        files = [os.path.join(dp, f) for dp, _d, fs in os.walk(args.input)
                 for f in sorted(fs) if f.lower().endswith('.war')]
        is_dir = True

    for p in files:
        data = open(p, 'rb').read()
        samples = convert(data, args.mode)
        if is_dir or args.output.lower().endswith(os.sep):
            out = os.path.join(args.output, os.path.splitext(os.path.basename(p))[0] + '.wav')
        else:
            out = args.output
        write_wav(out, samples, args.rate)
        print('  %-18s %6d B -> %6d samples  %.2fs @%d  -> %s' % (
            os.path.basename(p), len(data), len(samples),
            len(samples) / args.rate, args.rate, os.path.basename(out)))


if __name__ == '__main__':
    main()