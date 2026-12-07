# 明確選用的擷取交付

嵌入 `PanelumiCore` 的程式可透過
`LaunchOptions(captureHandoffProvider: receiver)` 提供單一
`CaptureHandoffProvider`。未注入或 `button` 為 `nil` 時，工具列不新增按鈕。
普通複製、儲存、釘選與文字辨識都不通知接收端。

## 接點

- `identifier`：穩定識別字，參與啟動選項的等價性比對。
- `@MainActor var button: CaptureHandoffButton?`：已本地化的 `title`
  與 SF Symbol 名稱 `systemImage`。編輯開始時取顯示快照；點擊時重查，
  已撤回便留在編輯器。沒有額外快捷鍵。
- `@MainActor func receive(_ handoff: CaptureHandoff)`：同步、不拋錯、
  不回傳替代輸出。接收端可自行啟動非同步工作並負責後續介面與錯誤。

按鈕位於既有輸出區，釘選之後、關閉之前。它提交待完成文字，
等待已選視窗合成並關閉選取介面，再走與普通輸出相同的密度裁決、
標註和可見浮水印合成。交付不會先寫檔、複製或釘選。

`CaptureHandoff` 只提供唯讀值：

- `image: CGImage`：合成後的完整像素；寬高以影像為準。
- `pixelsPerPoint: CGFloat`：實際密度，不隨後續顯示器改變。
- `watermarkText: String?`：包含隱藏浮水印的文字。可見浮水印已在像素內；
  隱藏文字僅供中繼資料，不應再次畫入影像。
- `exportSettings`：交付當下普通匯出偏好的 `format: UTType`、
  `quality: Double`、`folder: URL`、`filenameStem: String`。
  檔名主體沿用既有命名規則，但尚未保留檔名或建立檔案。

交付不暴露螢幕、視窗、編輯器或可修改的偏好引用。擷取或取圖失敗仍由
原本的擷取介面呈現，不通知接收端。普通儲存的編碼與中繼資料行為不變。

## 驗證

`CaptureHandoffAPITests`、`CaptureHandoffTests` 與
`CaptureHandoffOutputTests` 使用中性接收端和固定影像，涵蓋：
無動作的工具列影像比對、鍵盤與取消、撤回、待完成文字、防連點、
單／多視窗等待、失敗、1x／2x 像素、浮水印、匯出快照，以及普通輸出回歸。

支援機型上的實際工具列操作、1x／2x 與混合密度多螢幕（含左側或上方
副螢幕）仍需人工確認；固定影像測試不代表已驗證真實螢幕擷取權限與像素。
