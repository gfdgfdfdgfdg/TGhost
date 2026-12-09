import Foundation

func check(_ condition: @autoclosure () -> Bool, _ label: String) {
    guard condition() else { fatalError("FAIL: " + label) }
    print("PASS: " + label)
}
let json = try JSONSerialization.jsonObject(with: Data(#"{"order":"9223372036854775807","id":9007199254740991,"ids":["-100123",42]}"#.utf8)) as! [String: Any]
check(json.int64("order") == Int64.max, "TDLib string int64 retains precision")
check(json.int64("id") == 9007199254740991, "int53 retains precision")
check(json.int64Array("ids") == [-100123, 42], "mixed numeric and string IDs")
let user = UserProfile.from(["id": 5, "first_name": "Test", "usernames": ["active_usernames": ["test_user"]], "profile_photo": ["small": ["id": 91]]])
check(user.username == "test_user", "active username")
check(user.photoFileId == 91, "profile small is file, not photoSize")
var message: [String: Any] = ["id": 1048576, "chat_id": 7, "date": 1, "is_outgoing": true, "sending_state": ["@type": "messageSendingStatePending"], "content": ["@type": "messageText", "text": ["text": "hello"]]]
let pending = MessageItem.from(message)!
check(pending.isPending && !pending.sendFailed, "pending delivery state")
check(!pending.canSave, "protected content defaults to non-exportable")
message["sending_state"] = ["@type": "messageSendingStateFailed"]
message["can_be_saved"] = true
let failed = MessageItem.from(message)!
check(failed.sendFailed && !failed.isPending && failed.canSave, "failed delivery state")
message["content"] = ["@type": "messagePhoto", "photo": ["sizes": [["width": 320, "height": 200, "photo": ["id": 12]]]]]
let photo = MessageItem.from(message)!
check(photo.photoFileId == 12 && photo.photoWidth == 320, "message photo uses photoSize.photo")
check(MessageItem.from([:]) == nil, "missing message ID rejected")
let session = TelegramSession(["id": "9223372036854775806", "is_current": true])
check(session.id == Int64.max - 1 && session.isCurrent, "session ID retains precision")
print("Protocol model tests complete")

let content = TDContent.photo(path: "/tmp/test.jpg", width: 640, height: 480, caption: "caption")
check(content.string("@type") == "inputMessagePhoto", "photo content constructor")
check(content.dict("photo")?.string("@type") == "inputPhoto", "photo wrapper matches pinned TDLib")
check(content.dict("photo")?.dict("photo")?.string("@type") == "inputFileLocal", "local photo file nesting")
check(TDContent.reply(to: 1048576).string("@type") == "inputMessageReplyToMessage", "concrete reply constructor")
check(TDContent.text("hello").dict("text")?.string("text") == "hello", "formatted text payload")

var ledger = TDRequestLedger()
let first = ledger.register(context: "history:1", now: 100, timeout: 10)
let second = ledger.register(context: "history:1", now: 100, timeout: 20)
check(first != second, "repeated logical requests get distinct transport tokens")
check(ledger.resolve(first) == "history:1", "response resolves original context")
check(ledger.resolve(first) == nil, "duplicate result ignored")
check(ledger.expire(at: 119).isEmpty, "requests not expired early")
check(ledger.expire(at: 120) == ["history:1"], "request expires at deadline")
check(ledger.resolve(second) == nil, "late response cannot revive expired request")
_ = ledger.register(context: "send:1", now: 200, timeout: 45)
check(ledger.cancelAll() == ["send:1"] && ledger.expire(at: 300).isEmpty, "shutdown clears outstanding requests")

// Chat-list protocol ordering and signed 64-bit order preservation.
func testChat(id: Int64, order: Int64, pinned: Bool = false) -> ChatSummary {
    ChatSummary(
        id: id,
        title: "chat-\(id)",
        kind: .private,
        unreadCount: 0,
        lastText: "",
        lastDate: nil,
        order: order,
        photoFileId: nil,
        photoPath: nil,
        isMuted: false,
        isPinned: pinned,
        lastSenderName: nil
    )
}

let chatListInput = [
    testChat(id: 4, order: 100, pinned: false),
    testChat(id: 3, order: 100, pinned: true),
    testChat(id: 9, order: 0),
    testChat(id: 1, order: -1),
    testChat(id: 2, order: Int64.max),
    testChat(id: 5, order: 50),
]
let sortedChats = ChatListLogic.sortedVisible(chatListInput)
check(sortedChats.map(\.id) == [2, 4, 3, 5], "TDLib order/id descending, order zero removed; pinned does not override order")
check(sortedChats.first?.order == Int64.max, "chat order retains int64 precision")

let positions: [[String: Any]] = [
    ["list": ["@type": "chatListArchive"], "order": "999", "is_pinned": true],
    ["list": ["@type": "chatListMain"], "order": "9223372036854775807", "is_pinned": false],
]
check(ChatListLogic.mainPosition(in: positions)?.order == Int64.max, "main-list int64 string order parsed exactly")
check(ChatListLogic.mainPosition(in: positions)?.isPinned == false, "archive pinned flag cannot replace main pinned flag")
check(ChatListLogic.mainPosition(in: []) == nil, "absent main position is not an explicit removal")
let removedPosition: [[String: Any]] = [["list": ["@type": "chatListMain"], "order": 0, "is_pinned": false]]
check(ChatListLogic.mainPosition(in: removedPosition)?.order == 0, "explicit order zero removes a chat")
check(ChatListLogic.mainPosition(in: [["list": ["@type": "chatListMain"], "order": "9223372036854775807"]])?.order == Int64.max, "string int64 order")
print("Chat-list protocol tests complete")

// Wire-format regression based on tdlib/td@96f502d3 td_api.tl:
// chatPosition list:ChatList order:int64 is_pinned:Bool source:ChatSource = ChatPosition;
// Synthetic IDs/text only; no account data. Keep JSON keys independent of app builders.
let wireChat = try JSONSerialization.jsonObject(with: Data(#"{"@type":"updateNewChat","chat":{"id":42,"positions":[{"@type":"chatPosition","list":{"@type":"chatListMain"},"order":"9223372036854775807","is_pinned":false}]}}"#.utf8)) as! [String: Any]
let snapshotPosition = ChatListLogic.mainPosition(in: wireChat.dict("chat")!.array("positions"))
check(snapshotPosition != nil, "real chatPosition.list schema recognizes existing chat")
var wireSummary = testChat(id: 42, order: snapshotPosition?.order ?? 0)
check(ChatListLogic.sortedVisible([wireSummary]).map(\.id) == [42], "received snapshot becomes visible instead of false empty list")
let wireUpdate = try JSONSerialization.jsonObject(with: Data(#"{"@type":"updateChatPosition","chat_id":42,"position":{"@type":"chatPosition","list":{"@type":"chatListMain"},"order":"1234567890123456789","is_pinned":true}}"#.utf8)) as! [String: Any]
let changedPosition = ChatListLogic.mainPosition(in: [wireUpdate.dict("position")!])!
wireSummary.order = changedPosition.order
wireSummary.isPinned = changedPosition.isPinned
check(wireSummary.order == 1234567890123456789 && wireSummary.isPinned, "live position update uses same schema as snapshot")
check(ChatListLogic.mainPosition(in: [["list": ["@type": "chatListArchive"], "order": "123"]]) == nil, "archive-only position does not leak into main list")
check(ChatListLogic.mainPosition(in: [["chat_list": ["@type": "chatListMain"], "order": "123"]]) == nil, "request field chat_list is not a valid chatPosition field")
wireSummary.order = ChatListLogic.mainPosition(in: [["list": ["@type": "chatListMain"], "order": "0"]])!.order
check(ChatListLogic.sortedVisible([wireSummary]).isEmpty, "live order zero removes formerly visible chat")

