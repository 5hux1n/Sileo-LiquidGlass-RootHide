//
//  SourceErrorsViewController.swift
//  Sileo
//
//  Created by CoolStar on 7/9/19.
//  Copyright © 2022 Sileo Team. All rights reserved.
//

import UIKit

class SourcesErrorsViewController: SileoViewController {
    public var attributedString: NSAttributedString?
    @IBOutlet weak var errorOutputText: UITextView?
    @IBOutlet weak private var dismissButton: UIButton?
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
    }
    
    override func viewDidLoad() {
        if self.title == nil {
            self.title = String(localizationKey: "Refreshing_Sources_Page")
        }
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        
        if let navBar = navigationController?.navigationBar {
            let appearance = UINavigationBarAppearance()
            appearance.configureWithTransparentBackground()
            appearance.titleTextAttributes = [.foregroundColor: UIColor.white]
            appearance.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
            navBar.standardAppearance = appearance
            navBar.scrollEdgeAppearance = appearance
            navBar.compactAppearance = appearance
            navBar.titleTextAttributes = [.foregroundColor: UIColor.white]
        }
        if let attributedString = attributedString {
            errorOutputText?.attributedText = transform(attributedString: attributedString)
        }
        if let glassButton = dismissButton as? SileoGlassButton {
            glassButton.overrideUserInterfaceStyle = .dark
            glassButton.glassProminent = false
            glassButton.usesGlassForeground = true
            glassButton.glassRegion = .content
            glassButton.glassFont = .systemFont(ofSize: 16, weight: .semibold)
            glassButton.refreshGlass()
        }
        dismissButton?.setTitle(String(localizationKey: "Done"), for: .normal)
        
        self.statusBarStyle = .lightContent
    }
    
    @IBAction func dismiss(_ sender: Any?) {
        dismiss(animated: true, completion: nil)
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
    }
    
    func transform(attributedString: NSAttributedString) -> NSAttributedString {
        guard let str = attributedString.mutableCopy() as? NSMutableAttributedString else {
            return attributedString
        }
        guard let font = UIFont(name: "Menlo-Regular", size: 12) else {
            return attributedString
        }
        
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.paragraphSpacing = 4
        
        str.addAttributes([
            NSAttributedString.Key.font: font,
            NSAttributedString.Key.paragraphStyle: paragraphStyle
        ], range: NSRange(location: 0, length: str.length))
        return str
    }
}
