import SwiftUI
import PhotosUI

/// TO DO — the quick list (Phase 1 shape): write one fast at
/// the top, tick it when it is done. The todos array of
/// record: {id, text, done, calTaskId}. A linked to-do
/// (calTaskId set) is its calendar task wearing a list face;
/// ticking here ticks the day's instance too, through the
/// task door — the shipped app's one-truth rule.
/// Text stays short; linked to-dos still tick their calendar task too.
struct TodosView: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var theme: ThemeStore
    @State private var draft = ""
    @FocusState private var fieldFocus: Bool
    @StateObject private var voice = VoiceBox()
    @State private var photo: PhotosPickerItem? = nil
    @State private var statusLine: String? = nil

    private var todos: [PaceTodo] { session.state?.todos ?? [] }
    private var pendingTodos: [PaceTodo] {
        todos.filter { !$0.done && $0.calTaskId == nil }
    }
    private var pendingMinutes: Int {
        guard let state = session.state else { return 0 }
        return state.todos.filter { !$0.done }.reduce(0) { total, todo in
            if let taskId = todo.calTaskId,
               let task = state.tasks.first(where: { $0.id == taskId }) {
                return total + Int(task.durationMin)
            }
            return total + 20
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("To do")
                    .font(.paceBody(13))
                    .fontWeight(.bold)
                    .foregroundStyle(PaceColor.waterDeep)
                    .textCase(.uppercase)
                Text("Catch it fast.")
                    .font(.paceHeading(28))
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.inkOnBackground)

                entryRow
                captureRow
                if let statusLine {
                    Text(statusLine)
                        .font(.paceBody(13))
                        .foregroundStyle(PaceColor.softInk)
                        .accessibilityIdentifier("todos.status")
                }

                if todos.isEmpty {
                    emptyState
                } else {
                    summaryCard
                    ForEach(todos) { todo in
                        todoRow(todo)
                    }
                    Button(action: movePendingToToday) {
                        Label("All to my day", systemImage: "calendar")
                            .font(.paceBody(16))
                            .fontWeight(.semibold)
                            .foregroundStyle(PaceColor.white)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(LinearGradient.paceHero)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .disabled(pendingTodos.isEmpty)
                    .opacity(pendingTodos.isEmpty ? 0.55 : 1)
                    .accessibilityIdentifier("todos.toToday")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 22)
        }
        .scrollIndicators(.hidden)
        .background(ThemedBackground())
        .dropDestination(for: String.self) { ids, _ in
            session.drop(ids, onTodos: true)
            return !ids.isEmpty
        }
        .navigationTitle("To do")
        .accessibilityIdentifier("todos.screen")
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    let found = MessyNotes.clean(await NoteScanner.read(image))
                    draft += (draft.isEmpty ? "" : "\n") + found
                }
                photo = nil
            }
        }
    }

    private var entryRow: some View {
        HStack(spacing: 8) {
            TextField("Type it. Any size.", text: $draft)
                .environment(\.colorScheme, .light)
                .font(.paceBody(16))
                .foregroundStyle(PaceColor.pine)
                .focused($fieldFocus)
                .submitLabel(.done)
                .onSubmit(add)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(PaceColor.white)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(PaceColor.waterMid, lineWidth: 1))
                .accessibilityIdentifier("todos.field")
            Button(action: add) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(PaceColor.white)
                    .frame(width: 52, height: 52)
                    .background(PaceColor.stillWater)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add")
            .accessibilityIdentifier("todos.add")
        }
    }

    private var captureRow: some View {
        HStack(spacing: 8) {
            Button {
                voice.toggle { heard in draft = heard }
            } label: {
                Label(voice.listening ? "Listening" : "Speak",
                      systemImage: voice.listening ? "mic.fill" : "mic")
                    .font(.paceBody(14))
                    .fontWeight(.semibold)
                    .foregroundStyle(PaceColor.waterDeep)
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(PaceColor.white)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(PaceColor.waterMid, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("todos.mic")

            PhotosPicker(selection: $photo, matching: .images) {
                Label("Photo", systemImage: "camera")
                    .font(.paceBody(14))
                    .fontWeight(.semibold)
                    .foregroundStyle(PaceColor.waterDeep)
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(PaceColor.white)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(PaceColor.waterMid, lineWidth: 1))
            }
            .accessibilityIdentifier("todos.photo")
        }
    }

    private var summaryCard: some View {
        PaceCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("\(PaceEngine.duration(pendingMinutes)) of small stuff")
                        .font(.paceBody(14))
                        .fontWeight(.bold)
                        .foregroundStyle(PaceColor.pine)
                    Spacer(minLength: 0)
                    Text("\(todos.filter(\.done).count)/\(todos.count)")
                        .font(.paceBody(12))
                        .fontWeight(.semibold)
                        .foregroundStyle(PaceColor.waterDeep)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(PaceColor.waterLight.opacity(0.25))
                        .clipShape(Capsule())
                }
                HStack(spacing: 4) {
                    ForEach(todos) { todo in
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(todo.done ? PaceColor.green : PaceColor.waterLight)
                            .frame(maxWidth: .infinity)
                            .frame(height: 10)
                    }
                }
            }
        }
    }

    private func todoRow(_ todo: PaceTodo) -> some View {
        HStack(spacing: 10) {
            Button {
                toggle(todo)
            } label: {
                Image(systemName: todo.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 23))
                    .foregroundStyle(todo.done ? PaceColor.green : PaceColor.waterMid)
                    .frame(width: 40, height: 42)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("todos.tick.\(todo.id)")

            Text(todo.text)
                .font(.paceBody(15))
                .foregroundStyle(todo.done ? PaceColor.softInk : PaceColor.pine)
                .strikethrough(todo.done)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !todo.done {
                Text("\(minutes(for: todo))m")
                    .font(.paceBody(12))
                    .fontWeight(.semibold)
                    .foregroundStyle(PaceColor.waterDeep)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(PaceColor.waterLight.opacity(0.25))
                    .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(PaceColor.white)
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .contentShape(Rectangle())
        .draggable("todo:" + todo.id)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("todos.row.\(todo.id)")
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Spacer(minLength: 26)
            Image("SkipFront")
                .resizable()
                .scaledToFit()
                .frame(width: 126, height: 126)
                .accessibilityHidden(true)
            Text("Empty is allowed.")
                .font(.paceHeading(22))
                .fontWeight(.semibold)
                .foregroundStyle(PaceColor.pine)
            Text("Type one thing.")
                .font(.paceBody(14))
                .foregroundStyle(PaceColor.softInk)
            Spacer(minLength: 24)
        }
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("todos.empty")
    }

    private func minutes(for todo: PaceTodo) -> Int {
        guard let taskId = todo.calTaskId,
              let task = session.state?.tasks.first(where: { $0.id == taskId }) else { return 20 }
        return Int(task.durationMin)
    }

    private func add() {
        let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        guard session.userID != nil else {
            fieldFocus = false
            statusLine = "Sign in to save your to-dos."
            return
        }
        draft = ""
        statusLine = nil
        session.addTodo(text: value)
        fieldFocus = false
    }

    private func movePendingToToday() {
        let ids = pendingTodos.map { "todo:" + $0.id }
        guard !ids.isEmpty else { return }
        session.drop(ids, onDay: PaceState.todayString)
    }

    private func toggle(_ todo: PaceTodo) {
        let done = !todo.done
        session.setTodoDone(todoId: todo.id, done: done)
        if let taskId = todo.calTaskId {
            session.setTaskDone(taskId: taskId, dayKey: PaceState.todayString, done: done)
        }
    }
}
