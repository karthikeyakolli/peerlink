# Comprehensive User Journey Maps & Flow Architectures

**Document ID:** `PEERLINK-RESEARCH-04`  
**Reference Target:** `com.lenovo.anyshare.gps` (v6.55.59_ud)  
**Scope:** End-to-end journey maps for all transfer and connection modalities  

---

## Journey 1: Standard Offline High-Speed Send Journey

```mermaid
sequenceDiagram
    autonumber
    actor Sender as Sender Device
    actor Receiver as Receiver Device

    Note over Sender,Receiver: Phase 1: Mode Activation & Permissions
    Sender->>Sender: Opens PeerLink Home -> Taps [SEND]
    Sender->>Sender: Selects Files in Category Picker (Photos, APKs, Docs)
    Sender->>Sender: Taps [SEND (5 Files - 142 MB)]
    Receiver->>Receiver: Opens PeerLink Home -> Taps [RECEIVE]
    Receiver->>Receiver: Verifies Hardware (Wi-Fi Direct / SoftAP active)
    Receiver->>Receiver: Enters Radar Beaconing & Displays QR Code

    Note over Sender,Receiver: Phase 2: Discovery & Handshake
    Sender->>Sender: Launches Radar Discovery Canvas
    Receiver-->>Sender: Wi-Fi Direct Beacon / BLE Presence Advertised
    Sender->>Sender: Renders Receiver Avatar on Radar Circle
    Sender->>Receiver: Sender Taps Avatar -> Sends Handshake Request (Ed25519 Identity)
    Receiver->>Receiver: Displays Incoming Connection Prompt: "Sender Pixel 8 wants to connect"
    Receiver->>Sender: Receiver Accepts -> Establishes TLS 1.3 Encrypted Socket

    Note over Sender,Receiver: Phase 3: Manifest Exchange & Transfer
    Sender->>Receiver: Transmits Transfer Manifest (File count, names, sizes, SHA-256 hashes)
    Receiver->>Sender: Acknowledges Manifest -> Ready for Stream
    loop For each chunk in files (64KB - 256KB)
        Sender->>Receiver: Binary Chunk Payload Stream
        Receiver->>Receiver: Writes to Cache Buffer & Verifies Hash
        Receiver->>Sender: Periodic ACK (Bytes Received)
        Sender->>Sender: Updates Real-time Speedometer & Progress Bar
    end

    Note over Sender,Receiver: Phase 4: Verification & Completion
    Receiver->>Receiver: Performs SHA-256 integrity verification
    Receiver->>Receiver: Moves file from staging to Vault/Recents
    Receiver->>Sender: Final Batch Completed Acknowledgment
    Sender->>Sender: Displays Success Screen & Transfer Summary
    Receiver->>Receiver: Shows File in Recents with instant Open/Play badge
```

---

## Journey 2: Optical QR Code Fallback Pairing Journey

```mermaid
sequenceDiagram
    autonumber
    actor Sender as Sender Device
    actor Receiver as Receiver Device

    Receiver->>Receiver: Taps [RECEIVE] -> Generates Dynamic QR Code
    Note over Receiver: QR Code Payload:<br/>{"wfd_ssid":"DIRECT-PeerLink-84",<br/>"ip":"192.168.49.1",<br/>"port":55283,<br/>"pubkey":"ed25519_abc...",<br/>"token":"auth_7f8a..."}
    Sender->>Sender: In Radar Screen, taps [Scan QR Code]
    Sender->>Sender: Activates Camera Viewfinder
    Sender->>Receiver: Points camera at Receiver screen
    Sender->>Sender: Optical scan detects & decodes JSON payload
    Sender->>Receiver: Connects directly to Wi-Fi SSID with encoded credentials
    Sender->>Receiver: Initiates Authenticated Socket Connection with Token
    Receiver->>Receiver: Validates Token & Ed25519 Fingerprint
    Receiver-->>Sender: Connection Confirmed
    Note over Sender,Receiver: Transfer begins immediately with 0 discovery delay
```

---

## Journey 3: WebShare (Zero-Install Browser Distribution)

```mermaid
sequenceDiagram
    autonumber
    actor Host as Host Device (PeerLink)
    actor Client as Any Client (iPhone / Mac / Linux / PC)

    Host->>Host: Selects Files -> Taps [WebShare]
    Host->>Host: Starts Local HTTP Server on Port 8080 / 52042
    Host->>Host: Displays Wi-Fi SSID / URL & QR Code on Screen
    Note over Host: Displays: "http://192.168.43.1:8080"
    Client->>Host: Connects to Host's Wi-Fi network
    Client->>Client: Opens Safari / Chrome / Firefox
    Client->>Host: Navigates to http://192.168.43.1:8080
    Host-->>Client: Returns Responsive Web Portal UI
    Note over Client: Web Portal renders file list with Download buttons
    Client->>Host: Clicks "Download All (.zip)" or individual file
    Host->>Client: Streams binary file payload over HTTP chunked encoding
    Client->>Client: Saves file to browser downloads folder
    Host->>Host: Updates active WebShare progress session dashboard
```

---

## Journey 4: Connect to PC Desktop Journey

```mermaid
sequenceDiagram
    autonumber
    actor Mobile as Mobile Device (Android)
    actor Desktop as Desktop App (Windows / macOS)

    Desktop->>Desktop: Launches PeerLink Desktop (Background Node Active)
    Desktop->>Desktop: Broadcasts mDNS service on local subnet (`_peerlink._tcp`)
    Mobile->>Mobile: Taps [Connect PC] on Home Dashboard
    Mobile->>Mobile: Discovers Desktop instance on local subnet
    Mobile->>Desktop: Taps Desktop card -> Sends Pairing Request
    Desktop->>Desktop: Displays Authorization Banner: "Allow Android Phone?"
    Desktop-->>Mobile: Pair Approved -> Session Established
    Note over Mobile,Desktop: Full Bidirectional Channel Open
    Mobile->>Desktop: Can drag files, browse mobile storage via scoped RPC, or push clipboard
    Desktop->>Mobile: Can drag files into desktop drop zone to send to mobile instantly
```

---

## Journey 5: Interrupted Transfer Automatic Recovery Journey

```mermaid
sequenceDiagram
    autonumber
    actor Sender as Sender
    actor Receiver as Receiver

    Note over Sender,Receiver: Transfer in Progress (File: 1.5 GB Video, at 920 MB)
    Sender--xReceiver: Physical link breaks (Distance / Wi-Fi interference)
    Sender->>Sender: Catches SocketException -> Freezes state at offset 920 MB
    Receiver->>Receiver: Freezes partial staging file (`video.mp4.part`) at 920 MB
    Note over Sender,Receiver: Both devices alert: "Connection interrupted. Reconnecting..."
    Receiver-->>Sender: Wi-Fi connection re-established
    Sender->>Receiver: Re-connects socket -> Sends `RESUME_SESSION` (TransferId)
    Receiver->>Receiver: Inspects `.part` file on disk -> Calculates local offset: 964,689,920 bytes
    Receiver->>Sender: Returns `ACK_RESUME` (Starting Offset: 964,689,920)
    Sender->>Sender: Seeks file handle to offset 964,689,920
    Sender->>Receiver: Resumes streaming chunk 3769 onwards
    Receiver->>Receiver: Appends to existing staging file until 1.5 GB reached
    Receiver->>Receiver: Verifies complete file SHA-256 hash matches original manifest
    Receiver-->>Sender: Final Success ACK
    Note over Sender,Receiver: 0 bytes lost, 0 duplicate data transferred!
```
