#!/usr/bin/env python3
"""VOICEVOX の声の一覧（lib/read_aloud/voicevox/voicevox_catalog.dart）を作る（フォークで追加）。

公式の VOICEVOX/voicevox_vvm を手元に置き、その README の
「音声ライブラリ利用規約」と「対応表（トーク）」から、声・番号・クレジット・規約を写す。
ファイルの大きさと SHA-256 は vvms/ の実物から計算する。

使い方:
    git clone https://github.com/VOICEVOX/voicevox_vvm   # 0.17.1 のタグ
    python3 tool/gen_voicevox_catalog.py ../voicevox_vvm > lib/read_aloud/voicevox/voicevox_catalog.dart
"""

import hashlib
import os
import re
import sys

# APK・Windows 版に同梱するモデル（CI と合わせる）
BUNDLED = ["0.vvm", "11.vvm"]

# 設定に保存する名前（voicevox:<id>）。以前の版から使っている声は名前を変えない。
KNOWN_IDS = {
    "四国めたん": "metan",
    "ずんだもん": "zundamon",
    "春日部つむぎ": "tsumugi",
    "ナースロボ＿タイプＴ": "nurserobo",
    "中部つるぎ": "tsurugi",
    "暁記ミタマ": "mitama",
    "里石ユカ": "yuka",
    "九州そら": "sora",
    "東北きりたん": "kiritan",
}

# 声の並び（同梱の声を先に）
FIRST = ["四国めたん", "ずんだもん", "春日部つむぎ", "ナースロボ＿タイプＴ"]

# スタイル名から、演技のどれに使うかを決める言葉
EMOTIONS = {
    "amaama": ["あまあま", "喜び", "楽々", "楽しい", "元気", "うきうき", "嬉しい", "明るい"],
    "tsuntsun": ["ツンツン", "怒り", "不機嫌", "おこ"],
    "sasayaki": ["ささやき", "囁き", "ウィスパー"],
    "hisohiso": ["ヒソヒソ", "ひそひそ", "内緒話"],
    "namidame": ["なみだめ", "悲しみ", "哀しみ", "かなしみ", "泣き", "絶望", "しょんぼり"],
}


def parse(readme):
    text = open(readme, encoding="utf-8").read()
    terms_part = text.split("# 音声ライブラリ利用規約", 1)[1].split("<!-- terms end -->", 1)[0]
    terms = {}
    for block in re.split(r"^## ", terms_part, flags=re.M)[1:]:
        name, body = block.split("\n", 1)
        name = name.strip()
        credit = re.search(r"「(VOICEVOX[^」]*)」", body)
        urls = re.findall(r"^(https?://\S+)", body, flags=re.M)
        terms[name] = (credit.group(1) if credit else f"VOICEVOX:{name}", urls[-1] if urls else "")

    talk = text.split("## トーク", 1)[1].split("\n## ", 1)[0]
    rows = []
    for line in talk.splitlines():
        m = re.match(r"^\| (\d+\.vvm) \| (.+?) \| (.+?) \| (\d+) \|$", line)
        if m:
            rows.append((m.group(1), m.group(2), m.group(3), int(m.group(4))))
    return terms, rows


def dart_str(s):
    return "'" + s.replace("\\", "\\\\").replace("'", "\\'").replace("$", "\\$") + "'"


def main():
    root = sys.argv[1]
    terms, rows = parse(os.path.join(root, "README.md"))

    characters = {}
    order = []
    for file, name, style, sid in rows:
        if name not in characters:
            characters[name] = []
            order.append(name)
        characters[name].append((style, sid, file))
    order = FIRST + [n for n in order if n not in FIRST]
    # 利用規約が README に載っていない声（例: 雨晴はう）は、使ってよい根拠が無いので出さない
    order = [n for n in order if n in terms]

    out = []
    w = out.append
    w("// このファイルは tool/gen_voicevox_catalog.py で作ったものです。手で直さないでください。")
    w("// 元: VOICEVOX/voicevox_vvm 0.17.1 の README（利用規約と、モデルと声の対応表）")
    w("")
    w("// 一覧のため、行の長さの決まりを外す")
    w("// ignore_for_file: lines_longer_than_80_chars")
    w("")
    w("import 'package:novelty/read_aloud/voicevox/voicevox_character.dart';")
    w("")
    w("/// 使える VOICEVOX の声（同梱の声が先）。")
    w("const voicevoxCharacters = [")
    used_ids = set()
    for name in order:
        styles = characters[name]
        normal = next((s for s in styles if s[0] == "ノーマル"), styles[0])
        picked = {}
        for key, words in EMOTIONS.items():
            for style, sid, _ in styles:
                if sid != normal[1] and any(word in style for word in words):
                    picked.setdefault(key, sid)
        # ささやきとヒソヒソは、片方しか無ければもう片方にも使う
        if "sasayaki" in picked and "hisohiso" not in picked:
            picked["hisohiso"] = picked["sasayaki"]
        if "hisohiso" in picked and "sasayaki" not in picked:
            picked["sasayaki"] = picked["hisohiso"]
        cid = KNOWN_IDS.get(name, f"vv{normal[1]}")
        assert cid not in used_ids, cid
        used_ids.add(cid)
        credit, url = terms[name]
        w("  VoicevoxCharacter(")
        w(f"    id: {dart_str(cid)},")
        w(f"    name: {dart_str(name)},")
        w(f"    normal: {normal[1]},")
        for key in ["amaama", "tsuntsun", "sasayaki", "hisohiso", "namidame"]:
            if key in picked:
                w(f"    {key}: {picked[key]},")
        w(f"    credit: {dart_str(credit)},")
        w(f"    terms: {dart_str(url)},")
        w("  ),")
    w("];")
    w("")
    w("/// 声の種類の番号 → その声が入っているモデルのファイル。")
    w("const voicevoxModelOfStyle = <int, String>{")
    for file, name, style, sid in rows:
        w(f"  {sid}: {dart_str(file)}, // {name}（{style}）")
    w("};")
    w("")
    w("/// 同梱しているモデル。")
    w("const voicevoxBundledModels = [" + ", ".join(dart_str(b) for b in BUNDLED) + "];")
    w("")
    w("/// あとから追加できるモデル（ファイル名・入っている声・大きさ・SHA-256）。")
    w("const List<({String file, String voices, String styles, int bytes, String sha256})>")
    w("voicevoxModelFiles = [")
    files = sorted({r[0] for r in rows}, key=lambda f: int(f.split(".")[0]))
    for file in files:
        if file in BUNDLED:
            continue
        path = os.path.join(root, "vvms", file)
        data = open(path, "rb").read()
        names = []
        for _, name, _, _ in (r for r in rows if r[0] == file):
            if name not in names:
                names.append(name)
        styles = [f"{r[1]}（{r[2]}）" for r in rows if r[0] == file]
        w("  (")
        w(f"    file: {dart_str(file)},")
        w(f"    voices: {dart_str('・'.join(names))},")
        w(f"    styles: {dart_str('、'.join(styles))},")
        w(f"    bytes: {len(data)},")
        w(f"    sha256: {dart_str(hashlib.sha256(data).hexdigest())},")
        w("  ),")
    w("];")
    print("\n".join(out))


if __name__ == "__main__":
    main()
