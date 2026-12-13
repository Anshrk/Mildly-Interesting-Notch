//
//  LottieAnimationContainer.swift
//  boringNotch
//
//  Created by Richard Kunkli on 2024. 10. 29..
//

import SwiftUI
import Defaults

struct LottieAnimationContainer: View {
    @Default(.selectedVisualizer) var selectedVisualizer
    // Only local animation files are played; the default online animation (lottiefiles.com)
    // was removed so this build never contacts the internet.
    var body: some View {
        if let visualizer = selectedVisualizer, visualizer.url.isFileURL {
            LottieView(url: visualizer.url, speed: visualizer.speed, loopMode: .loop)
        } else {
            EmptyView()
        }
    }
}

#Preview {
    LottieAnimationContainer()
}
