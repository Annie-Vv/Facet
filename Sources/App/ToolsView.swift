// SPDX-License-Identifier: GPL-3.0-only
//
//  ToolsView.swift
//  The Tools home: only the two kept tools remain — Call Recording
//  Tones and Supervision Lock (Configuration Profiles). Every other
//  tool was removed from the app.
//

import SwiftUI

struct ToolsView: View {
    // The only tools in this build, sorted by localized title length
    // (short → long) at render time.
    private var tools: [ToolEntry] {
        ToolEntry.sortedByTitle([
            ToolEntry(icon: "waveform",
                      title: L("Call Recording Tones"),
                      detail: L("Silence the disclosure beeps"),
                      destination: AnyView(CallToneTool())),
            ToolEntry(icon: "doc.badge.gearshape",
                      title: L("Supervision Lock"),
                      detail: L("Delete contents of ConfigurationProfiles"),
                      destination: AnyView(ConfigurationProfilesTool())),
        ])
    }

    var body: some View {
        List {
            Section {
                ForEach(tools) { tool in
                    toolRow(tool)
                }
            }
        }
        .navigationTitle(Brand.name)
    }

    @ViewBuilder
    private func toolRow(_ tool: ToolEntry) -> some View {
        if let destination = tool.destination {
            NavigationLink {
                destination
            } label: {
                ToolRow(icon: tool.icon, title: tool.title, detail: tool.detail)
            }
        } else if let action = tool.action {
            Button(action: action) {
                ToolRow(icon: tool.icon, title: tool.title, detail: tool.detail)
            }
        }
    }
}

/// One tool row's data; sorted by title length within its section.
private struct ToolEntry: Identifiable {
    let id = UUID()
    let icon: String
    let title: String
    let detail: String
    var destination: AnyView?
    var action: (() -> Void)?

    init(icon: String, title: String, detail: String, destination: AnyView? = nil, action: (() -> Void)? = nil) {
        self.icon = icon
        self.title = title
        self.detail = detail
        self.destination = destination
        self.action = action
    }

    /// Short → long by the title's actual rendered width (so "AI 整理桌面" sorts by how wide it
    /// really is, not its raw character count), keeping the original order for ties.
    static func sortedByTitle(_ entries: [ToolEntry]) -> [ToolEntry] {
        let font = UIFont.preferredFont(forTextStyle: .body)
        func width(_ s: String) -> CGFloat {
            (s as NSString).size(withAttributes: [.font: font]).width
        }
        return entries.enumerated()
            .sorted { lhs, rhs in
                let lw = width(lhs.element.title)
                let rw = width(rhs.element.title)
                if abs(lw - rw) > 0.5 { return lw < rw }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }
}

struct ToolRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.primary)
                .frame(width: 34, height: 34)
                .facetGlassSurface(cornerRadius: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
    }
}
