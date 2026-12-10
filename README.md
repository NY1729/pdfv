# pdfv

macOS 向けの小さな PDF ビューア。Objective-C + Cocoa + PDFKit。

## ビルドと起動

    gui/build.sh                                      # -> gui/build/pdfv.app
    open gui/build/pdfv.app                           # 起動 (ファイル選択パネルが開く)
    open -a "$PWD/gui/build/pdfv.app" file.pdf        # ファイル指定 (Dock / アプリへのドロップも可)

要件: macOS 11 以降、Xcode Command Line Tools。

## 機能

| 機能 | 操作 |
|---|---|
| ファイル選択 | ⌘O (複数選択可) / Dock へドロップ / コマンドライン引数 |
| タブ | 1 ファイル = 1 タブ。タブバーに常に表示、クリックで移動。タブバー右端の「＋」/ ⌘T で新規タブ、⌘W で閉じる |
| 拡大縮小 | ⌘+ / ⌘= / ⌘- / ⌘0 (幅に合わせる)、トラックパッドのピンチ |
| コピー | テキストを選択して ⌘C、⌘A で全選択 |
| パスワード付き PDF | 入力ダイアログで開く |

- 最後のタブを閉じるとアプリは終了する (ファイル選択パネルを閉じただけでは終了しない)
- 初期ウィンドウは画面の表示領域の 85% 以内 (最大 860×960)

## 構成

    gui/main.m       アプリ本体 (ウィンドウ・タブ・メニュー・ズーム)
    gui/Info.plist   バンドル情報 (PDF ドキュメントタイプ、フォルダ利用の説明文)
    gui/build.sh     pdfv.app を作ってアドホック署名する
