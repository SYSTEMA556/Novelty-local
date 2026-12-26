"""青空文庫の作品の、文字数と人気順位の索引を作る。

使い方:
    git clone --depth 1 https://github.com/aozorahack/aozorabunko_text
    python3 tool/build_aozora_index.py aozorabunko_text assets/aozora/index.tsv.gz

- 文字数: 青空文庫のテキストの写し（aozorabunko_text）から数える。
  冒頭の題名と記号の説明、ルビ、［＃…］の注記、底本の情報、空白は数えない。
- 人気順位: 青空文庫の公式「2022年通年アクセスランキング（XHTML版）」の500位まで。
  https://www.aozora.gr.jp/access_ranking/2022_xhtml.html
  写しは tool/aozora_ranking_2022_xhtml.tsv（順位・タブ・作品ID）。

1行に「作品ID・タブ・文字数・タブ・順位」。分からない欄は空。
"""
import glob
import gzip
import os
import re
import sys

SEPARATOR = re.compile(r'^-{20,}\s*$', re.M)
SOURCE_NOTE = re.compile(r'^[　 ]*底本[：:「]', re.M)


def body_length(text):
    text = text.replace('\r\n', '\n').replace('\r', '\n')
    lines = list(SEPARATOR.finditer(text))
    if len(lines) >= 2 and lines[0].start() < 3000 and lines[1].start() < 12000:
        text = text[lines[1].end():]
    else:
        blank = text.find('\n\n')
        if 0 <= blank < 600:
            text = text[blank:]
    notes = list(SOURCE_NOTE.finditer(text))
    if notes:
        text = text[:notes[-1].start()]
    text = re.sub(r'※［＃[^］\n]*］', '※', text)  # 外字は1文字
    text = re.sub(r'［＃[^］\n]*］', '', text)
    text = re.sub(r'《[^》\n]*》', '', text)
    return len(re.sub(r'[｜\s　]', '', text))


def main(source, out):
    ranks = {}
    here = os.path.dirname(os.path.abspath(__file__))
    with open(os.path.join(here, 'aozora_ranking_2022_xhtml.tsv')) as f:
        for line in f:
            rank, work = map(int, line.split('\t'))
            assert work not in ranks, work
            ranks[work] = rank
    assert sorted(ranks.values()) == list(range(1, len(ranks) + 1))

    files = {}
    for path in sorted(glob.glob(f'{source}/cards/*/files/*/*.txt')):
        match = re.match(r'(\d+)_', os.path.basename(path))
        if match:
            files.setdefault(int(match[1]), []).append(path)
    counts = {}
    for work, paths in files.items():
        # 同じ作品に複数あれば、番号の大きい（新しい）もの
        newest = max(
            paths,
            key=lambda p: int(re.findall(r'\d+', os.path.basename(p))[-1]),
        )
        with open(newest, 'rb') as f:
            length = body_length(f.read().decode('cp932', 'replace'))
        if length > 0:
            counts[work] = length

    rows = [
        f'{work}\t{counts.get(work, "")}\t{ranks.get(work, "")}'
        for work in sorted(counts.keys() | ranks.keys())
    ]
    with open(out, 'wb') as f:
        f.write(gzip.compress('\n'.join(rows).encode(), 9, mtime=0))
    print(f'文字数 {len(counts)}作品・順位 {len(ranks)}作品・{os.path.getsize(out)}バイト')


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
