# DAT Viewer 1.0.1

受信したwinmail.datや一般のDATファイルをMacで確認・保存する日本語アプリです。macOS Monterey 12.0以降を対象に、Intel MacとApple Silicon搭載Macの両方で使えるUniversal版を用意しました。アカウント、ネット接続、追加ランタイムは不要です。

## ダウンロード

**[DAT Viewer 1.0.1 をダウンロード（DMG・Intel / Apple Silicon）](https://github.com/25im0047-commits/dat-viewer/releases/download/v1.0.1/DAT-Viewer-1.0.1-universal.dmg)**

[リリース一覧](https://github.com/25im0047-commits/dat-viewer/releases)の「Assets」からも入手できます。インストールには拡張子が `.dmg` のファイルを選んでください。

**macOS 12.7.6をお使いの方へ**　1.0.1を選んでください。旧版1.0.0はmacOS 14以降のApple Silicon専用です。1.0.1は両CPU向けの最低OSを12.0に設定し、現行の検証機で動作を確認しました。12.7.6実機での起動は未検証です。[検証の詳細](TEST_RESULTS.md)

> このバージョンはアドホック署名で、Appleの公証を受けていません。ダウンロードしたアプリはmacOSが起動を制限する場合があります。セキュリティ設定を無効にせず、必要に応じて下の手順でソースからビルドしてください。

## 使い方

1. DMGを開き、「DAT Viewer.app」をApplicationsにドラッグします。ディスクを取り出し、「アプリケーション」からDAT Viewerを起動します。
2. メールの添付をFinderに保存し、DATをウィンドウにドロップします。複数ファイルを選べます。⌘Oでも開けます。
3. 左で元ファイル、中央で添付を選び、右でプレビューします。件名をクリックすると、取得できた送信者や本文を確認できます。一般のDATでは、ファイル自体が中央に1件表示されます。
4. ⌘キーを押しながら複数選択し、⌘Sで保存先フォルダを選びます。中央の項目をFinderにドラッグする操作にも対応します。「すべて保存」は選んだDATの全件が対象で、検索で隠れた項目も含みます。箱のメニューで全件または選択分をZIPにできます。

Finderの「このアプリケーションで開く」からも選べます。ダブルクリックはそのMacの既定アプリ設定に従います。このアプリは関連付けを強制変更しません。

## 操作のヒント

- ⌘Fで名前・形式を絞り込み、⌘Iで詳細、⇧⌘Sで全件保存、⌘とカンマで設定を開きます。列幅は境界をドラッグして調整できます。左の×は一覧から閉じる操作で、元ファイルは変わりません。
- 詳細では元DATと添付を切り替え、先頭16バイト、推定形式、MIME、サイズ、文字コード、解析結果、警告、HEXとASCII、テキストを確認できます。「次を検索」で得られる位置は、選択したデータの先頭からのバイト数です。
- 「外部で開く」は一時コピーを既定のアプリに渡します。編集する場合は先に保存してください。要注意項目ではこの操作を表示しません。
- 同名ファイルは「 (2)」などを付けて保存します。Finderへのドラッグ時はFinderの指定名に従い、保存時点で衝突した場合は中止します。一括保存の途中で失敗した場合は先に完了した項目が残ります。

## 対応形式と制限

| 内容 | 対応範囲 |
|---|---|
| TNEF / winmail.dat | 通常添付、MAPIバイナリ添付、Unicode長名とANSI名、件名、送信者、取得できた本文を表示。CP932などのコードページを参照 |
| PDF・画像 | PDFKitとImageIOを使用。PNG、JPEG、GIF、TIFF、BMP、WebP、HEIF、AVIFを静止画表示。最大辺2400px |
| Word・Excel・PowerPoint | DOCXは本文抜粋を優先しQuick Lookに切替可能。XLSX、PPTXと判定可能な旧DOC、XLS、PPTはQuick Look。表示範囲やレイアウトはOS依存 |
| テキスト・JSON・XML・CSV | 先頭64 KiBを表示。UTF-8、BOM付きUTF-16、Shift JIS、EUC-JP、ISO-2022-JPを推定。HTML・SVGはソースとして表示 |
| 音声・動画 | WAV、MP3、M4A、FLAC、AIFF、MP4、MOV、AVIを判定。AVKitで手動再生。対応コーデックに限る |
| ZIP | 中央ディレクトリの名前を最大100件表示。ZIP内の個別ファイルの取り出し、暗号解除、再帰展開は非対応 |
| gzip・7z・RAR・tar | 識別と元データ保存。解凍なし |
| その他・空・破損 | テキスト抜粋、詳細表示、バイト検索。壊れたTNEFでは取得できた範囲を表示して警告 |

独自バイナリの復号は行いません。テキスト、CSV、旧Office形式や文字コードは誤判定することがあります。HEXは1ページ1024バイト。テキストのページ境界で複数バイト文字が欠ける場合があります。内部検索はUTF-8・Shift JIS・UTF-16LE/BEでの完全一致で、圧縮データの中は対象外です。

TNEFの全仕様には対応していません。圧縮RTFだけの本文、入れ子のメッセージ、OLEオブジェクト、参照添付、暗号化、一部のMAPI型は取り出せない場合があります。本文の取得上限は128 KiBです。メール全体のEMLやBase64文字列は直接の対象外です。

## 安全性と容量

- 本体に通信権限を付けず、App Sandboxで実行します。HTMLやスクリプトは実行しません。Quick Look、外部アプリ、クラウド同期フォルダはOSや各アプリの設定に従います。機密ファイルはローカルの保存先を選んでください。
- 実行形式などに警告し、パス成分・制御文字を処理します。保存時は実行ビットを付けず新しいファイルを排他的に作成します。ウイルス検査は行いません。
- 元ファイルは読み取り専用で保持し、抽出は512 KiBずつ処理します。1ファイル1 TiBまで、同時32件、添付512件、TNEF属性3万件。チェックサム検証は合計256 MiBまでで、省略時は通知します。
- PDFと画像の入力は各32 MiBまで、画像は8000万画素まで。一時コピーは合計256 MiBまで。プレビューの切替時に不要なコピーを解放し、外部アプリ用は通常終了時に削除します。異常終了時は次回起動時に停止済みセッションを整理します。OS側のキャッシュは対象外です。
- ZIPの参照は4096項目、中央ディレクトリ2 MiB、申告展開サイズ合計256 MiBが上限です。異常な圧縮率等では表示を制限します。DOCXの本文取得のみ、最大4 MiBの本文XMLをメモリ内で展開してCRCを検証します。ZIP書き出しは無圧縮のZIP32で、合計4 GiB弱までです。

## ビルドとテスト

ソースZIPを展開してMacで実行します。ビルド環境にはCommand Line ToolsとSwift 6.1相当、両CPUのターゲットを含むSDKが必要です。対象OSのMac自体に開発環境は不要です。テストにはPython 3も必要です。

```sh
./build.sh ./release --dmg
./test.sh
```

build.shは両CPU用にコンパイルし、lipoで結合してから署名します。Tests/check-bundle.shがInfo.plistと両方の実行コードの最低OSを検査します。test.shは標準で開発機のCPU向けに実行します。Rosettaが利用可能なApple Silicon搭載Macでは `DAT_ARCH=x86_64 ./test.sh` でIntel用テストも実行できます。

出力先に同名アプリがある場合は別のフォルダを指定してください。compiler.sh は旧CLTのSwiftBridging二重定義を検出した場合に限り一時オーバーレイを使います。システムのファイルは編集しません。検証機ではhdiutilに非推奨の警告が出ますが、生成・検証に成功しています。

Core/Source.swiftは範囲読み取りと名前の安全処理、Detection.swiftは判定と共通モデル、TNEF.swiftはメール解析と添付範囲の取得、Archive.swiftとWordText.swiftは圧縮形式の読み取り、Export.swiftは保存を担当します。新しいコンテナ解析はContainerParserに準拠させAnalyzer.parsersに登録します。AppにはSwiftUI画面、AppKitの表、プレビュー管理、設定、一時領域管理があります。

## ライブラリとライセンス

- Apple標準のSwiftUI、AppKit、Foundation、UniformTypeIdentifiers、ImageIO、PDFKit、Quick Look UI、Quartz、AVFoundation、AVKit等を動的に利用します。AppleのSDK・macOSの使用条件が適用されます。
- システムの[zlib](https://zlib.net/zlib_license.html)をCRC32と制限付きDEFLATE展開に動的利用します。zlib License。ライブラリ本体の同梱や改変はありません。
- TNEFは[Microsoft公開仕様](https://learn.microsoft.com/en-us/openspecs/exchange_server_protocols/ms-oxtnef/c27c89ec-7f8b-48d3-9e27-dc7600d23854)をもとにSwiftで実装しました。[MimeKit](https://github.com/jstedfast/MimeKit)（MIT、.NET）、[ytnef](https://github.com/Yeraze/ytnef)と[tnef](https://github.com/verdammelt/tnef)（GPL-2.0系、C）を調査しました。いずれも調査時に更新履歴があり、追加ランタイム、Cの入力境界、配布条件の管理を減らすためコードは組み込んでいません。
- 公開サンプルは検証限定で再配布しません。任意の人工Office資料作成用Tests/office.pyは開発時に限りpython-docx、openpyxl、python-pptx（いずれもMIT）を使用します。標準テストには不要です。
