#!/bin/bash
# Claude Code Hook: .md ファイルが書き出されたとき、.html/ ディレクトリに HTML 変換を保存
# PostToolUse (Write, Edit) で呼び出される
# ユーザーの選択により「ファンシーHTML」も生成可能

INPUT=$(cat)

# tool_input.file_path を取得
FILE_PATH=$(echo "$INPUT" | python3 -c "
import json, sys
d = json.load(sys.stdin)
ti = d.get('tool_input', {})
print(ti.get('file_path', ''))
" 2>/dev/null)

# .md ファイルでなければ何もしない
if [[ ! "$FILE_PATH" == *.md ]]; then
    exit 0
fi

# ファイルが存在しなければ何もしない
if [[ ! -f "$FILE_PATH" ]]; then
    exit 0
fi

# 除外: 特定ファイル名、特定ディレクトリ配下
BASENAME_CHECK=$(basename "$FILE_PATH")
case "$BASENAME_CHECK" in
    CHANGELOG.md|CLAUDE.md|MEMORY.md) exit 0 ;;
esac
case "$FILE_PATH" in
    */node_modules/*|*/.html/*|*/.claude/*|*/.git/*|*/.kiro/*) exit 0 ;;
esac

# MD→HTML変換を行うかダイアログで確認
DO_CONVERT=$(osascript -e "
set theFile to \"$(basename "$FILE_PATH")\"
set theResult to button returned of (display dialog \"Markdownファイルが更新されました:\" & return & return & theFile & return & return & \"HTML変換を行いますか?\" buttons {\"スキップ\", \"HTML生成\"} default button 2 with title \"MD → HTML Hook\" giving up after 20)
return theResult
" 2>/dev/null)

# 「スキップ」または gave up (タイムアウト) の場合は何もしない
if [[ "$DO_CONVERT" != "HTML生成" ]]; then
    exit 0
fi

# 出力先ディレクトリとファイル名を決定
DIR=$(dirname "$FILE_PATH")
BASENAME=$(basename "$FILE_PATH")
HTML_DIR="${DIR}/.html"
HTML_FILE="${HTML_DIR}/${BASENAME}.html"
BEAUTIFUL_FILE="${HTML_DIR}/${BASENAME}.beautiful.html"

# .html/ ディレクトリを作成
mkdir -p "$HTML_DIR"

# python-markdown で通常変換
python3 -c "
import markdown, sys, pathlib

src = pathlib.Path(sys.argv[1])
text = src.read_text(encoding='utf-8')
html_body = markdown.markdown(text, extensions=['tables', 'fenced_code', 'toc', 'nl2br'])

html_doc = f'''<!DOCTYPE html>
<html lang=\"ja\">
<head>
<meta charset=\"utf-8\">
<meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\">
<title>{src.stem}</title>
<style>
  body {{ font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; max-width: 800px; margin: 2em auto; padding: 0 1em; line-height: 1.6; color: #333; }}
  pre {{ background: #f4f4f4; padding: 1em; overflow-x: auto; border-radius: 4px; }}
  code {{ background: #f4f4f4; padding: 0.2em 0.4em; border-radius: 3px; font-size: 0.9em; }}
  pre code {{ background: none; padding: 0; }}
  table {{ border-collapse: collapse; width: 100%; }}
  th, td {{ border: 1px solid #ddd; padding: 0.5em; text-align: left; }}
  th {{ background: #f4f4f4; }}
  blockquote {{ border-left: 4px solid #ddd; margin: 0; padding-left: 1em; color: #666; }}
  h1, h2, h3 {{ border-bottom: 1px solid #eee; padding-bottom: 0.3em; }}
</style>
</head>
<body>
{html_body}
</body>
</html>'''

pathlib.Path(sys.argv[2]).write_text(html_doc, encoding='utf-8')
" "$FILE_PATH" "$HTML_FILE" 2>/dev/null

# ファンシーHTML変換するかダイアログで確認
CHOICE=$(osascript -e "
set theFile to \"$BASENAME\"
set theResult to button returned of (display dialog \"Markdownファイルが生成されました:\" & return & return & theFile & return & return & \"ファンシーHTML（インフォグラフィック）も生成しますか?\" buttons {\"No (通常HTMLのみ)\", \"Yes (ファンシー生成)\"} default button 1 with title \"MD → HTML Hook\" giving up after 15)
return theResult
" 2>/dev/null)

if [[ "$CHOICE" == "Yes (ファンシー生成)" ]]; then
    # バックグラウンドで claude -p を使ってファンシーHTML生成
    (
        MD_CONTENT=$(cat "$FILE_PATH")
        claude -p --tools "" --output-format text "あなたはMarkdownをインフォグラフィック風HTMLに変換する専門家です。
以下のルールを厳守してください:
- 出力は <!DOCTYPE html> で始まる完全なHTMLドキュメントのみ
- 説明文、コメント、マークダウンのコードフェンス(\`\`\`)は一切含めない
- draw.ioスタイルの図、SVGアイコン、CSSアニメーション、グラデーションを活用
- 情報を流麗にビジュアライズしたインフォグラフィック風デザイン
- 単一HTMLファイルで完結（外部リソース参照なし）

変換対象のMarkdown:

${MD_CONTENT}" > "$BEAUTIFUL_FILE"

        # 完了通知とブラウザで開く
        if [[ -s "$BEAUTIFUL_FILE" ]]; then
            open "$BEAUTIFUL_FILE" 2>/dev/null
            osascript -e "display notification \"ファンシーHTML生成完了: $BASENAME.beautiful.html\" with title \"MD → HTML Hook\"" 2>/dev/null
        else
            osascript -e "display notification \"ファンシーHTML生成に失敗しました\" with title \"MD → HTML Hook\"" 2>/dev/null
        fi
    ) &

    # 通常HTMLもブラウザで開く
    open "$HTML_FILE" 2>/dev/null &
else
    # 通常HTMLのみブラウザで開く
    open "$HTML_FILE" 2>/dev/null &
fi

exit 0
