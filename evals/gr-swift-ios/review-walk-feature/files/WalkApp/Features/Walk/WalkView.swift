import SwiftUI

struct WalkView: View {
    @ObservedObject var viewModel: WalkViewModel

    var body: some View {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short

        return VStack(spacing: 12) {
            Text("Walking \(viewModel.session.petName)")
            Text("Started " + formatter.string(from: viewModel.session.startedAt))
            Text(String(format: "%.2f km", viewModel.session.distance / 1000))
            if viewModel.session.status == "finished" && viewModel.session.distance > 5000 {
                Image(systemName: "star.fill")
                Text("Long walk! \(Int(viewModel.session.distance * 0.06)) kcal")
            }
            Image(systemName: "pause.circle")
                .onTapGesture { viewModel.state = .paused }
        }
    }
}
