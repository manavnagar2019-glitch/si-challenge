import PhotosUI
import SpottedCore
import SwiftUI
import UniformTypeIdentifiers

/// Where the current coordinates came from, so the screen can say so while
/// the fields still hold those exact values.
private struct CoordinateSource: Equatable {
    enum Kind: Equatable {
        case photo
        case currentLocation
    }

    let kind: Kind
    let longitude: String
    let latitude: String
    let accuracyMeters: Double?
}

private enum VisionState: Equatable {
    case idle
    case running
    case failed(String)
}

private enum SubmissionState: Equatable {
    case idle
    case sending(MockEndpoint)
    case finished(SubmissionOutcome, MockEndpoint)

    var isSending: Bool {
        if case .sending = self { return true }
        return false
    }
}

@MainActor
struct ReviewView: View {
    // Photo
    @State private var photo: SelectedPhoto?
    @State private var pickerItem: PhotosPickerItem?
    @State private var photoError: String?
    @State private var showCamera = false
    @State private var showFileImporter = false

    // Description
    @State private var description = ""
    @State private var aiSuggestion: String?
    @State private var visionState: VisionState = .idle
    @State private var visionModel: VisionModel = .gemini
    @State private var visionTask: Task<Void, Never>?

    // Location
    @State private var address = ""
    @State private var longitude = ""
    @State private var latitude = ""
    @State private var reviewedLocation: ReviewedLocation?
    @State private var coordinateSource: CoordinateSource?
    @State private var isLocating = false
    @State private var locationError: String?
    @StateObject private var locationProvider = LocationProvider()

    // Report details
    @State private var graffitiLocation: GraffitiLocation = .unknown
    @State private var anonymous = true
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var email = ""
    @State private var phone = ""

    // Submission
    @AppStorage("submitEndpoint") private var endpoint: MockEndpoint = .hosted
    @State private var submissionState: SubmissionState = .idle
    @State private var activeRequestID: UUID?
    @State private var draftRevision = 0

    #if os(macOS)
    @State private var visionJob: VisionJob?
    #endif
    /// iPhone: the Mac (or other machine) running mock-backend, which asks
    /// Gemini for the description. Remembered between launches.
    @AppStorage("aiServer") private var aiServer = ""


    private var canConfirmLocation: Bool {
        guard let location = ReportTranslator.location(address: address, longitude: longitude, latitude: latitude) else {
            return false
        }
        return KnoxvilleCityLimits.contains(location.coordinates)
    }

    /// True when the coordinate fields hold a valid point outside Knoxville,
    /// whether it came from the photo, the current location or typing.
    private var coordinatesOutsideCityLimits: Bool {
        guard let lon = Double(longitude.trimmingCharacters(in: .whitespacesAndNewlines)),
              let lat = Double(latitude.trimmingCharacters(in: .whitespacesAndNewlines)),
              lon.isFinite, lat.isFinite, (-180...180).contains(lon), (-90...90).contains(lat) else {
            return false
        }
        return !KnoxvilleCityLimits.contains(latitude: lat, longitude: lon)
    }

    var body: some View {
        NavigationStack {
            Form {
                brandHeader
                photoSection
                descriptionSection
                locationSection
                whereSection
                contactSection
                submissionSection
            }
            .disabled(submissionState.isSending)
            .formStyle(.grouped)
            .navigationTitle("Spot-it")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button("Demo data", action: fillSyntheticSample)
                        .help("Fill in synthetic sample text and coordinates for a demo")
                }
            }
            .onChange(of: anonymous) {
                guard activeRequestID == nil else { return }
                if anonymous {
                    firstName = ""
                    lastName = ""
                    email = ""
                    phone = ""
                }
                markDraftEdited()
            }
            .onChange(of: pickerItem) {
                guard let item = pickerItem else { return }
                Task {
                    defer { pickerItem = nil }
                    do {
                        if let data = try await item.loadTransferable(type: Data.self) {
                            applyPhoto(SelectedPhoto(data: data, origin: .library))
                        } else {
                            photoError = "That photo couldn't be loaded."
                        }
                    } catch {
                        photoError = "That photo couldn't be loaded: \(error.localizedDescription)"
                    }
                }
            }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { data in
                applyPhoto(SelectedPhoto(data: data, origin: .camera))
            }
            .ignoresSafeArea()
        }
        #elseif os(macOS)
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.image]) { result in
            switch result {
            case .success(let url):
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    applyPhoto(SelectedPhoto(data: data, origin: .file))
                } catch {
                    photoError = "That file couldn't be opened: \(error.localizedDescription)"
                }
            case .failure(let error):
                photoError = error.localizedDescription
            }
        }
        // Receives File > Import from iPhone or iPad > Take Photo.
        .importsItemProviders([.image]) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadDataRepresentation(for: .image) { data, error in
                Task { @MainActor in
                    if let data {
                        applyPhoto(SelectedPhoto(data: data, origin: .continuityCamera))
                    } else {
                        photoError = "The iPhone photo didn't arrive: \(error?.localizedDescription ?? "unknown error")"
                    }
                }
            }
            return true
        }
        #endif
    }

    // MARK: - Sections

    private var brandHeader: some View {
        Section {
            Image("SpotItLogo")
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 110)
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
                .accessibilityLabel("Spot It")
        }
    }

    private var photoSection: some View {
        Section("Photo") {
            if let photo, let image = Image(photoData: photo.data) {
                image
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 280)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .accessibilityLabel("Selected photo")
                Label(photo.origin.label, systemImage: "photo")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(captureTimeText(for: photo))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                PhotoPlaceholder()
                    .frame(height: 200)
            }

            #if os(iOS)
            if CameraPicker.isAvailable {
                Button {
                    showCamera = true
                } label: {
                    Label("Take photo", systemImage: "camera")
                }
            }
            #endif

            PhotosPicker(selection: $pickerItem, matching: .images) {
                Label("Choose from Photos", systemImage: "photo.on.rectangle")
            }

            #if os(macOS)
            Button {
                showFileImporter = true
            } label: {
                Label("Choose image file…", systemImage: "folder")
            }
            Text("To take a picture with your iPhone, choose File ▸ Import from iPhone ▸ Take Photo.")
                .font(.caption)
                .foregroundStyle(.secondary)
            #endif

            if let photoError {
                Label(photoError, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
            }
        }
    }

    private var descriptionSection: some View {
        Section("Description") {
            TextEditor(text: $description)
                .frame(minHeight: 90)
                .accessibilityLabel("Editable report description")
                .onChange(of: description) { markDraftEdited() }

            if photo != nil {
                #if os(macOS)
                Picker("AI model", selection: $visionModel) {
                    ForEach(VisionModel.allCases) { model in
                        Text(model.label).tag(model)
                    }
                }
                .disabled(visionState == .running)
                #endif

                #if os(iOS)
                TextField("AI server, e.g. my-mac.local:3000", text: $aiServer)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .disabled(visionState == .running)
                Text("The AI server is mock-backend running on your Mac (npm start). The phone sends the photo there, and the Mac asks Gemini.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                #endif
                if visionState == .running {
                    HStack {
                        ProgressView()
                        Text(visionProgressText)
                            .font(.caption)
                        Spacer()
                        Button("Cancel", action: cancelVision)
                    }
                } else {
                    Button {
                        runVision()
                    } label: {
                        Label("Suggest a description with AI", systemImage: "sparkles")
                    }
                }
            }

            if case .failed(let message) = visionState {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }

            if let aiSuggestion {
                VStack(alignment: .leading, spacing: 6) {
                    Text("AI suggestion (check it before you submit):")
                        .font(.caption.bold())
                    Text(aiSuggestion)
                        .font(.callout)
                    if description != aiSuggestion {
                        Button("Use this suggestion") { description = aiSuggestion }
                    }
                }
            }

            Text("You can always type the description yourself; AI help is optional.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var locationSection: some View {
        Section("Location") {
            TextField("Street, address or landmark", text: $address)
                .onChange(of: address) {
                    reviewedLocation = nil
                    markDraftEdited()
                }

            TextField("Longitude (X)", text: $longitude)
                .modifier(CoordinateKeyboard())
                .onChange(of: longitude) {
                    reviewedLocation = nil
                    markDraftEdited()
                }
            TextField("Latitude (Y)", text: $latitude)
                .modifier(CoordinateKeyboard())
                .onChange(of: latitude) {
                    reviewedLocation = nil
                    markDraftEdited()
                }

            coordinateSourceNote

            if coordinatesOutsideCityLimits {
                Label(outsideCityLimitsMessage, systemImage: "xmark.octagon.fill")
                    .foregroundStyle(.red)
            }

            Button {
                useCurrentLocation()
            } label: {
                if isLocating {
                    HStack {
                        ProgressView()
                        Text("Finding your location…")
                    }
                } else {
                    Label("Use my current location", systemImage: "location")
                }
            }
            .disabled(isLocating)
            Text("Only if you're standing at the graffiti right now.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let locationError {
                Label(locationError, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
            }

            Button {
                markDraftEdited()
                reviewedLocation = ReportTranslator.location(
                    address: address,
                    longitude: longitude,
                    latitude: latitude
                )
            } label: {
                Label("Confirm this location", systemImage: "checkmark.circle")
            }
            .disabled(!canConfirmLocation)

            if let reviewedLocation {
                Label("Confirmed: \(reviewedLocation.address)", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text("X \(reviewedLocation.coordinates.x), Y \(reviewedLocation.coordinates.y)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Enter or check the address and coordinates, then confirm them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("Only locations inside Knoxville city limits can be confirmed. The address is for review only and isn't geocoded.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var outsideCityLimitsMessage: String {
        let fromSource: CoordinateSource.Kind? = coordinateSource.flatMap { source in
            source.longitude == longitude && source.latitude == latitude ? source.kind : nil
        }
        switch fromSource {
        case .photo?:
            return "This photo was taken outside Knoxville city limits, so it can't be reported here."
        case .currentLocation?:
            return "You're outside Knoxville city limits, so this location can't be reported here."
        case nil:
            return "These coordinates are outside Knoxville city limits. Enter a location inside the city."
        }
    }

    @ViewBuilder
    private var coordinateSourceNote: some View {
        if let source = coordinateSource,
           source.longitude == longitude,
           source.latitude == latitude {
            let accuracy = source.accuracyMeters.map { String(format: " (±%.0f m)", $0) } ?? ""
            switch source.kind {
            case .photo:
                Label("Filled from the photo's GPS\(accuracy). Check it before confirming.",
                      systemImage: "mappin.and.ellipse")
                    .font(.caption)
            case .currentLocation:
                Label("Filled from your current location\(accuracy).", systemImage: "location.fill")
                    .font(.caption)
            }
        } else if let photo, !photo.metadata.hasCoordinates {
            Label(
                photo.origin.isFreshCapture
                    ? "This photo has no GPS. Use your current location if you're at the graffiti, or type coordinates."
                    : "This photo has no GPS. Type the coordinates.",
                systemImage: "location.slash"
            )
            .font(.caption)
            .foregroundStyle(.orange)
        }
    }

    private var whereSection: some View {
        Section("Where is the graffiti located?") {
            Picker("Location type", selection: $graffitiLocation) {
                ForEach(GraffitiLocation.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
            .pickerStyle(.menu)
            .onChange(of: graffitiLocation) { markDraftEdited() }

            Text("The City doesn't remove graffiti on private property.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var contactSection: some View {
        Section("Contact") {
            Toggle("Report anonymously", isOn: $anonymous)

            if !anonymous {
                TextField("First name", text: $firstName)
                    .onChange(of: firstName) { markDraftEdited() }
                TextField("Last name", text: $lastName)
                    .onChange(of: lastName) { markDraftEdited() }
                TextField("Email (optional)", text: $email)
                    .modifier(EmailKeyboard())
                    .onChange(of: email) { markDraftEdited() }
                TextField("Phone (optional)", text: $phone)
                    .modifier(PhoneKeyboard())
                    .onChange(of: phone) { markDraftEdited() }
                Text("Give your first and last name plus an email or phone.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var submissionSection: some View {
        Section("Submit") {
            Picker("Send to", selection: $endpoint) {
                ForEach(MockEndpoint.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
            .onChange(of: endpoint) { markDraftEdited() }

            #if os(iOS)
            if endpoint == .local {
                TextField("Mac server, e.g. my-mac.local:3000", text: $aiServer)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                Text("mock-backend on your Mac (npm start) checks the report and adds it to the spreadsheet. Same address as the AI server.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            #endif

            Button {
                submitReport()
            } label: {
                Label("Submit report to the mock", systemImage: "paperplane")
            }
            .disabled(submissionState.isSending)

            submissionStatus

            Text("Demo only: the mock accepts or rejects the report but never sends it to the City. The photo is not uploaded.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var submissionStatus: some View {
        switch submissionState {
        case .idle:
            EmptyView()
        case .sending(let target):
            ProgressView(target == .hosted ? "Sending to the hosted mock…" : "Sending to your Mac…")
        case .finished(let outcome, let submittedTo):
            switch outcome {
            case .received:
                Label(submittedTo == .local
                      ? "Accepted and added to the spreadsheet. Not sent to the City."
                      : "Accepted by the mock. Not sent to the City.",
                      systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            case .rejected(let message):
                failureLabel("Not accepted: \(message)")
            case .networkError(let message):
                failureLabel("Network error: \(message) Your draft is kept; nothing reached the City.")
            case .timeout:
                failureLabel("The request timed out. Your draft is kept; nothing reached the City.")
            case .cancelled:
                failureLabel("The request was cancelled. Your draft is kept; nothing reached the City.")
            case .unreadableResponse:
                failureLabel("The mock's reply couldn't be read. Your draft is kept; nothing reached the City.")
            case .unexpectedResponse(let message):
                failureLabel("Unexpected mock reply: \(message)")
            }
        }
    }

    private func failureLabel(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(.red)
    }

    // MARK: - Actions

    private func applyPhoto(_ newPhoto: SelectedPhoto) {
        cancelVision()
        photo = newPhoto
        photoError = nil
        aiSuggestion = nil
        visionState = .idle
        if let lat = newPhoto.metadata.latitude, let lon = newPhoto.metadata.longitude {
            setCoordinates(
                longitude: lon,
                latitude: lat,
                kind: .photo,
                accuracy: newPhoto.metadata.accuracyMeters
            )
        }
        markDraftEdited()
    }

    private func setCoordinates(
        longitude lon: Double,
        latitude lat: Double,
        kind: CoordinateSource.Kind,
        accuracy: Double?
    ) {
        let lonText = String(format: "%.6f", lon)
        let latText = String(format: "%.6f", lat)
        longitude = lonText
        latitude = latText
        reviewedLocation = nil
        coordinateSource = CoordinateSource(
            kind: kind,
            longitude: lonText,
            latitude: latText,
            accuracyMeters: accuracy
        )
    }

    private func useCurrentLocation() {
        locationError = nil
        isLocating = true
        Task {
            defer { isLocating = false }
            do {
                let location = try await locationProvider.currentLocation()
                setCoordinates(
                    longitude: location.coordinate.longitude,
                    latitude: location.coordinate.latitude,
                    kind: .currentLocation,
                    accuracy: location.horizontalAccuracy >= 0 ? location.horizontalAccuracy : nil
                )
                markDraftEdited()
            } catch {
                locationError = error.localizedDescription
            }
        }
    }

    private func runVision() {
        guard let photo else { return }
        #if os(macOS)
        cancelVision()
        let job = VisionJob()
        let photoID = photo.id
        let model = visionModel
        visionJob = job
        visionState = .running
        visionTask = Task {
            do {
                let text = try await job.describe(photo: photo.data, model: model)
                guard self.photo?.id == photoID else { return }
                aiSuggestion = text
                visionState = .idle
                if description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    description = text
                }
            } catch is CancellationError {
                visionState = .idle
            } catch {
                guard self.photo?.id == photoID else { return }
                visionState = .failed(error.localizedDescription)
            }
            visionJob = nil
        }
        #else
        cancelVision()
        let photoID = photo.id
        let server = aiServer
        let data = photo.data
        visionState = .running
        visionTask = Task {
            do {
                guard let jpeg = PhotoResizer.jpegForUpload(data) else {
                    throw VisionError.failed("The photo could not be converted to JPEG.")
                }
                let text = try await AIDescriptionClient.describe(jpeg: jpeg, server: server)
                guard self.photo?.id == photoID else { return }
                aiSuggestion = text
                visionState = .idle
                if description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    description = text
                }
            } catch is CancellationError {
                visionState = .idle
            } catch {
                guard self.photo?.id == photoID else { return }
                visionState = .failed(error.localizedDescription)
            }
        }
        #endif
    }

    private var visionProgressText: String {
        #if os(macOS)
        "Describing the photo on this Mac… this can take a few minutes."
        #else
        "Asking the AI server…"
        #endif
    }

    private func cancelVision() {
        visionTask?.cancel()
        visionTask = nil
        #if os(macOS)
        visionJob?.cancel()
        visionJob = nil
        #endif
        if visionState == .running { visionState = .idle }
    }

    private func fillSyntheticSample() {
        description = "Synthetic demo graffiti description; not a real report."
        address = "Sample Street & 1st Avenue"
        longitude = "-83.92"
        latitude = "35.96"
        coordinateSource = nil
        reviewedLocation = nil
        graffitiLocation = .unknown
        markDraftEdited()
    }

    private func submitReport() {
        guard activeRequestID == nil, !submissionState.isSending else { return }

        let draft = ReportDraft(
            description: description,
            reviewedLocation: reviewedLocation,
            locationAddress: address,
            longitude: longitude,
            latitude: latitude,
            graffitiLocation: graffitiLocation,
            anonymous: anonymous,
            firstName: firstName,
            lastName: lastName,
            email: email,
            phone: phone
        )

        let target = endpoint
        #if os(iOS)
        let url: URL
        if target == .local {
            guard let macURL = ServerAddress.url(server: aiServer, path: "/api/submit") else {
                draftRevision += 1
                submissionState = .finished(.rejected("Enter your Mac's server address (like my-mac.local:3000) first."), target)
                return
            }
            url = macURL
        } else {
            url = target.url
        }
        #else
        let url = target.url
        #endif
        let payload: MappedReportPayload
        switch ReportTranslator.translate(draft) {
        case .success(let translated):
            payload = translated
        case .failure(let error):
            draftRevision += 1
            submissionState = .finished(.rejected(error.localizedDescription), target)
            return
        }

        draftRevision += 1
        let requestRevision = draftRevision
        let requestID = UUID()
        activeRequestID = requestID
        submissionState = .sending(target)
        Task {
            let outcome = await MockSubmitter.submit(payload, to: url)
            // A late reply for an older request or an edited draft is ignored.
            guard activeRequestID == requestID, draftRevision == requestRevision else { return }
            activeRequestID = nil
            submissionState = .finished(outcome, target)
        }
    }

    private func markDraftEdited() {
        guard activeRequestID == nil else { return }
        draftRevision += 1
        if submissionState != .idle {
            submissionState = .idle
        }
    }

    private func captureTimeText(for photo: SelectedPhoto) -> String {
        guard let date = photo.capturedAt else {
            return "This photo doesn't record when it was taken."
        }
        return "Taken \(date.formatted(date: .abbreviated, time: .shortened))"
    }
}

// MARK: - Keyboard helpers (iPhone only; no-ops on Mac)

private struct CoordinateKeyboard: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        content.keyboardType(.numbersAndPunctuation).autocorrectionDisabled()
        #else
        content
        #endif
    }
}

private struct EmailKeyboard: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        content.keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
        #else
        content
        #endif
    }
}

private struct PhoneKeyboard: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        content.keyboardType(.phonePad)
        #else
        content
        #endif
    }
}
