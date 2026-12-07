import Splint
import SwiftData
import SwiftUI

/// Shows a book's details and lazily fetches extended metadata via a
/// `Job<BookMetadata>` owned as local `@State`. Persists a `Favorite`
/// row via SwiftData when the user taps "Add to Favorites."
public struct BookDetailView: View {
  let book: Book
  let client: BookClient

  @Environment(\.modelContext) private var modelContext
  @Query private var favorites: [Favorite]
  @State private var metadataJob = Job<BookMetadata>()

  public init(book: Book, client: BookClient) {
    self.book = book
    self.client = client
    let id = book.id
    _favorites = Query(
      filter: #Predicate<Favorite> { fav in
        fav.bookID == id
      })
  }

  public var body: some View {
    Form {
      Section("Book") {
        LabeledContent("Title", value: book.title)
        LabeledContent("Author", value: book.author)
        LabeledContent("Genre", value: book.genre)
        LabeledContent("Year", value: "\(book.year)")
      }
      Section("Metadata") {
        switch metadataJob.phase {
        case .idle, .running:
          ProgressView("Loading metadata…")
        case .completed:
          if let m = metadataJob.value {
            Text(m.description)
            LabeledContent("Pages", value: "\(m.pageCount)")
          }
        case .failed(let message):
          VStack(alignment: .leading) {
            Text("Couldn't load metadata").font(.headline)
            Text(message).font(.caption).foregroundStyle(.secondary)
            Button("Retry") { runMetadata() }
          }
        }
      }
      Section {
        if let existing = favorites.first {
          Button("Remove from Favorites", role: .destructive) {
            modelContext.delete(existing)
          }
          FavoriteNotesField(favorite: existing)
        } else {
          Button("Add to Favorites") {
            modelContext.insert(Favorite(bookID: book.id))
          }
        }
      }
    }
    .navigationTitle(book.title)
    .task(id: book.id) { runMetadata() }
  }

  private func runMetadata() {
    // Capture only operation inputs. Capturing the view also captures its
    // @State Job, retaining the owner until the operation finishes.
    let client = client
    let id = book.id
    metadataJob.run { try await client.fetchMetadata(id) }
  }
}

/// Edits a favorite's notes through a `@Bindable` projection of the
/// SwiftData model.
private struct FavoriteNotesField: View {
  @Bindable var favorite: Favorite

  var body: some View {
    TextField("Notes", text: $favorite.notes)
  }
}
