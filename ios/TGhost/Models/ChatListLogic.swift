import Foundation

enum ChatListLogic {
    static let mainListType = "chatListMain"

    struct Position: Equatable {
        let order: Int64
        let isPinned: Bool
    }

    static func mainPosition(in positions: [[String: Any]]) -> Position? {
        guard let main = positions.first(where: {
            // chatPosition uses `list`; only requests such as loadChats use `chat_list`.
            ($0.dict("list") ?? [:]).string("@type") == mainListType
        }) else { return nil }
        return Position(order: main.int64("order"), isPinned: main.bool("is_pinned"))
    }

    /// Telegram orders visible main-list chats by (order, chat.id), both descending.
    /// Chats with order == 0 are explicitly removed from the list.
    static func sortedVisible(_ values: [ChatSummary]) -> [ChatSummary] {
        values
            .filter { $0.order > 0 }
            .sorted { lhs, rhs in
                if lhs.order != rhs.order { return lhs.order > rhs.order }
                return lhs.id > rhs.id
            }
    }
}

