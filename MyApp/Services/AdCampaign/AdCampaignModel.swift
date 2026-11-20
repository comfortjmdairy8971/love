import Foundation

struct AdCampaignModel: Codable {
    let adUrl: String
    let thumbUrl: String
    let title: String
    let description: String
    let isActive: Bool
    let createdAt: Date
    let updatedAt: Date
    let isNew: Bool
    let priority: Int
    let hasDiscount: Bool
    let category: String

    init(
        adUrl: String,
        thumbUrl: String,
        title: String,
        description: String,
        isActive: Bool,
        createdAt: Date,
        updatedAt: Date,
        isNew: Bool,
        priority: Int,
        hasDiscount: Bool,
        category: String
    ) {
        self.adUrl = adUrl
        self.thumbUrl = thumbUrl
        self.title = title
        self.description = description
        self.isActive = isActive
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isNew = isNew
        self.priority = priority
        self.hasDiscount = hasDiscount
        self.category = category
    }

    enum CodingKeys: String, CodingKey {
        case adUrl = "ad_url"
        case thumbUrl = "thumb_url"
        case title
        case description
        case isActive = "is_active"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case isNew = "is_new"
        case priority
        case hasDiscount = "has_discount"
        case category
    }
}

struct AdCampaignListModel: Codable {
    let adList: [AdCampaignModel]

    enum CodingKeys: String, CodingKey {
        case adList = "ad_list"
    }
}
