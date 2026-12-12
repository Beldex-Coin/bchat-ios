import UIKit

public final class SearchBar : UISearchBar {
    
    public override init(frame: CGRect) {
        super.init(frame: frame)
        setUpBChatStyle()
    }
    
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUpBChatStyle()
    }
}

public extension UISearchBar {
    
    func setUpBChatStyle() {
        searchBarStyle = .minimal // Hide the border around the search bar
        barStyle = .black // Use Apple's black design as a base
        tintColor = Colors.titleColor // The cursor color
        let searchImage = #imageLiteral(resourceName: "searchbar_search").withTint(Colors.searchBarPlaceholder)!
        setImage(searchImage, for: .search, state: .normal)
        let clearImage = #imageLiteral(resourceName: "searchbar_clear").withTint(Colors.searchBarPlaceholder)!
        setImage(clearImage, for: .clear, state: .normal)
        let searchTextField: UITextField
        if #available(iOS 13, *) {
            searchTextField = self.searchTextField
        } else {
            searchTextField = self.value(forKey: "_searchField") as! UITextField
        }
        searchTextField.backgroundColor = Colors.searchBarBackground // The search bar background color
        searchTextField.textColor = Colors.titleColor
        if UIScreen.main.traitCollection.userInterfaceStyle == .light && !isLightMode {
            searchTextField.textColor = Colors.callCellTitle
        }
        if UIScreen.main.traitCollection.userInterfaceStyle == .dark && isLightMode {
            searchTextField.textColor = Colors.darkThemeTextBoxColor
        }
        searchTextField.attributedPlaceholder = NSAttributedString(string: NSLocalizedString("SEARCH", comment: ""), attributes: [ .foregroundColor : Colors.searchBarPlaceholder ])
        searchTextField.becomeFirstResponder()
        // The in-app language is stored under "PreferredLanguage" (see AppLanguage); this module cannot import it
        let preferredLanguage = UserDefaults.standard.string(forKey: "PreferredLanguage") ?? "en"
        let isRTL = Locale.characterDirection(forLanguage: preferredLanguage) == .rightToLeft
        let direction: CGFloat = isRTL ? -1 : 1
        searchTextField.textAlignment = isRTL ? .right : .natural
        setPositionAdjustment(UIOffset(horizontal: 4 * direction, vertical: 0), for: UISearchBar.Icon.search)
        searchTextPositionAdjustment = UIOffset(horizontal: 2 * direction, vertical: 0)
        setPositionAdjustment(UIOffset(horizontal: -4 * direction, vertical: 0), for: UISearchBar.Icon.clear)
    }
}
