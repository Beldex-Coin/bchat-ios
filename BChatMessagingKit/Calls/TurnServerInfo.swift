// Copyright © 2021 Beldex International. All rights reserved.

import Foundation

struct TurnServerInfo {
    
    let password: String
    let username: String
    let urls: [String]
    
    init?(attributes: JSON, random: Int? = nil) {
        if let passwordAttribute = (attributes["password"] as? String) {
            password = passwordAttribute
        } else {
            return nil
        }
        
        if let usernameAttribute = attributes["username"] as? String {
            username = usernameAttribute
        } else {
            return nil
        }
        
        
        //New code.
        if let urlsAttribute = attributes["urls"] as? [String], !urlsAttribute.isEmpty {
            if let random = random {
                urls = Array(urlsAttribute.shuffled().prefix(random))
            } else {
                urls = urlsAttribute
            }
        } else {
            return nil
        }
    }
}
