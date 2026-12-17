# DAT Viewer 1.0.1 検証結果

2026年12月17日。macOS Monterey 12.7.6を対象に含めたUniversal版です。検証機はApple Silicon、macOS 27.2.1、Swift 6.1.2、macOS 15.5 SDKです。**macOS 12.7.6実機とIntel Mac実機での起動は未検証です。** RosettaはCPUの互換動作を確認するために使用しました。

| 確認項目 | 結果 |
|---|---|
| 対応OS | Info.plist の LSMinimumSystemVersion と arm64・x86_64それぞれの Mach-O の minos はすべて12.0。ビルド時に検査 |
| コンパイル | 両CPU向けにmacOS 12.0を指定し、警告をエラー扱いした型検査に合格。ウィンドウ、詳細欄、ツールバー、プレビュー案内、値変更処理を移植 |
| オフラインテスト | arm64で44件、Rosetta経由のx86_64で44件合格。人工TNEFの8添付の保存・ZIP照合、処理前後の原本SHA-256一致を含む |
| 起動確認 | 現行の検証機で通常起動とx86_64指定起動を確認。両方で人工winmail.datの8件とPDF本文を表示 |
| 詳細・検索 | PDFのHEXと検索位置0x00000001を確認。Intel用の実行コードでファイル名の日本語絞り込みとShift JIS本文を表示 |
| 配布物 | DMGのチェックサム、読み取り専用マウント後のアプリ一致、両アーキテクチャのアドホック署名と最低OSを確認。Developer ID署名・公証なし |

新しいテスト記録は [Tests/monterey.log](Tests/monterey.log) に収録しています。以下は旧版で確認した機能と当時の試験範囲です。

---

# DAT Viewer 1.0.0 検証結果

2026年12月17日。Apple Silicon実機、macOS 27.2.1（26B131）、Swift 6.1.2、macOS 15.5 SDK、arm64 macOS 14.0ターゲット。利用者のメールは使っていません。

## 自動テスト

最終テストでは公開サンプル込みで47件のPASSを記録し、別途、処理前後のwinmail.datのSHA-256一致も確認しました。結果の抜粋ではなくPASSの全行をソース内のTests/verified.logに収録しています。標準の ./test.sh は人工データだけでオフライン再実行できます。

| ケース | 結果 |
|---|---|
| 人工winmail.dat | 8件、件名、送信者、本文、Unicode名とCP932名、MAPI内のPNGを取得 |
| 抽出の完全性 | PDF・PNG・テキスト・JSON・空の添付を含む8件を元データとバイト単位で比較し全件一致 |
| 個別・複数選択・全件・ZIP | 保存件数、衝突時の連番、ZIP内の8件とCRCをPythonのzipfileでも確認 |
| 不正なパス、同名、シンボリックリンク | パスを除去して指定先内に保存。既存のリンク先は変更なし。Finderの要求するファイル名が既に存在する場合は別名での誤成功なし |
| 破損・空・添付なし | 途中切れ、過大な属性長、MAPI過大件数、チェックサム不一致を通知。空や添付なしも正常終了 |
| 大容量・未知形式 | 8 GiB + 3バイトの疎ファイルでサイズと読み込み、独自バイナリの分類を確認。全8 GiBの実データ転送の速度測定ではない |
| 変更検知 | 読み込み後に元データを変更すると書き出しを中断し、作成途中のファイルを整理 |
| 圧縮データ | 高圧縮率の人工ZIPに警告。DOCX本文の制限付き読み取り、記号と日本語の復元に成功 |
| ドラッグ連携 | AppKitのNSItemProviderでURL受領からTNEF解析まで成功。NSFilePromiseProviderの書き出しデリゲートでPNGのバイト一致と宛先衝突を確認 |
| 一時領域 | 上限を超えるコピーを拒否し、一時ファイルの参照解放後に実体が消えることを確認。アプリ終了後も専用ディレクトリ内は空 |

## 公開サンプル

[MimeKitのTNEF検証データ](https://github.com/jstedfast/MimeKit/tree/master/UnitTests/TestData/tnef)の attachments.tnef を使用。入力のSHA-256は 058fea7a0e60c0c163cbab6e32322ad2d20b04aaefb63e2e2ee363f9690fcd20 です。

- zappa_av1.jpg は公開比較用データと全2937バイトが一致。
- bookmark.htm はTNEF内の85805バイトをそのまま保存。公開比較ファイルは85227バイトで、比較用データに限り578か所のLFをCRLFに戻すと全バイトが一致。製品側で改行変換は行いません。
- 追加の読み取り確認で long-filename、data-before-name、missing-filenames、MAPI_ATTACH_DATA_OBJ、body の5件から順に1、3、4、3、0件を列挙。これら5件は件数の観察のみです。

公開データを使って再実行する場合は、上記ディレクトリ構造で attachments.tnef、attachments/zappa_av1.jpg、attachments/bookmark.htm を用意し、親のtnefフォルダを ./test.sh の第1引数に渡します。

## 実アプリ

- Finderで人工winmail.datをダブルクリックし、終了状態から起動。件名と送信者、8項目、PDF本文を確認。起動用URLで6ファイル同時読み込みも確認しました。
- 標準パネルから開き、PNGを選択して保存後にcmpで一致。危険な拡張子の警告を確認。実際の「すべて保存」と「すべてをZIPで保存」の両方で8件ずつ元バイトと一致しました。保存した人工.commandには実行ビットがなく、macOSのquarantine属性が付いていました。
- ライトとダークの表示を確認し、右のプレビューが広くなるよう初期列幅を調整。詳細のPNG先頭16バイト表示と、IHDR検索でオフセット0x0Cを確認しました。
- 拡張子を.datにした人工OOXMLで、ExcelのセルとPowerPointのスライド内容を確認。WordではQuick Lookが読み込み中のままになるケースを再現し、DOCX本文優先に変更。修正版で日本語本文を確認しました。Quick Lookでの完全なレイアウト表示には依存しません。
- 人工WAV（無音）とMP4（単色）で2秒の再生時間、再生ボタンのオンへの切り替えを確認。音質や長時間再生は評価外です。
- アプリ本体の署名・権限を検査。App Sandboxとユーザー選択ファイルの読み書きだけを付与。DMGはhdiutil verifyでVALID、読み取り専用マウント後にアプリを再帰比較し差分なし。Applicationsリンク、署名検証、取り出し、納品先からの起動も確認しました。

## 検証範囲外

Finderとアプリをまたぐ実マウスのドロップ操作、Finderの右クリックメニューからの起動操作そのもの、外部アプリの編集動作、全Office世代と全メディアコーデック、別バージョンのmacOS、他のMacでのGatekeeper通過、OSのプレビューサービスを含む通信のパケット計測は未実施です。操作系の検証には開発途中のビルドを含みます。最終ビルドではWord本文、Finderダブルクリック、PDF、全件保存とZIP保存を再確認しました。
