//
//  DownloadConfirmButton.swift
//  Sileo
//
//  Created by CoolStar on 7/27/19.
//  Copyright © 2022 Sileo Team. All rights reserved.
//

import Foundation

class DownloadConfirmButton: SileoGlassButton {
    
    @IBInspectable var pleaseJustLetMeBeClearThankYouLoveYouBye: Bool = false {
        didSet { glassProminent = !pleaseJustLetMeBeClearThankYouLoveYouBye }
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        glassProminent = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        glassProminent = true
    }

    override func awakeFromNib() {
        super.awakeFromNib()
        glassProminent = !pleaseJustLetMeBeClearThankYouLoveYouBye
        refreshGlass()
    }
}
