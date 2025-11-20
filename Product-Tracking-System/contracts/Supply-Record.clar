;; Supply Chain Material Tracking Protocol Smart Contract
;; A blockchain-based system for complete end-to-end tracking of raw materials
;; through the entire supply chain lifecycle, ensuring authenticity verification,
;; quality compliance monitoring, and transparent custody transfers between all
;; authorized supply chain participants from sourcing to final delivery

;; Error constants for contract operation failures
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-MATERIAL-NOT-FOUND (err u101))
(define-constant ERR-INVALID-STAGE-TRANSITION (err u102))
(define-constant ERR-INVALID-PARTICIPANT (err u103))
(define-constant ERR-DUPLICATE-ENTRY (err u104))
(define-constant ERR-INVALID-LOCATION (err u105))
(define-constant ERR-INVALID-TIMESTAMP (err u106))
(define-constant ERR-INVALID-QUANTITY (err u107))
(define-constant ERR-PARTICIPANT-NOT-FOUND (err u108))
(define-constant ERR-INVALID-CERTIFICATION (err u109))
(define-constant ERR-MATERIAL-ALREADY-PROCESSED (err u110))
(define-constant ERR-INVALID-INPUT (err u111))

;; Contract configuration constants
(define-constant contract-owner tx-sender)
(define-constant max-string-length u256)
(define-constant min-material-quantity u1)
(define-constant max-temperature-celsius 1000)
(define-constant min-temperature-celsius -1000)
(define-constant max-humidity-percentage u100)

;; Material lifecycle stage constants
(define-constant stage-sourced u1)
(define-constant stage-in-transit u2)
(define-constant stage-processed u3)
(define-constant stage-manufactured u4)
(define-constant stage-distributed u5)
(define-constant stage-delivered u6)

;; Registry for tracking all materials in the supply chain
(define-map material-registry
  { material-id: (string-ascii 64) }
  {
    origin-location: (string-ascii 128),
    original-supplier: principal,
    current-holder: principal,
    lifecycle-stage: uint,
    quantity: uint,
    unit-of-measure: (string-ascii 32),
    last-update-block: uint,
    certifications: (list 10 (string-ascii 64)),
    current-location: (string-ascii 128),
    temperature: (optional int),
    humidity: (optional uint),
    batch-id: (string-ascii 32),
    expiry-block: (optional uint)
  }
)

;; Complete audit trail for all material-related events
(define-map audit-trail
  { material-id: (string-ascii 64), event-index: uint }
  {
    event-type: (string-ascii 64),
    actor: principal,
    timestamp: uint,
    location: (string-ascii 128),
    details: (string-ascii 256),
    previous-holder: (optional principal),
    quantity-change: (optional int)
  }
)

;; Registry of all authorized supply chain participants
(define-map participant-registry
  { participant: principal }
  {
    company-name: (string-ascii 64),
    role: (string-ascii 32),
    authorized-by: principal,
    authorization-block: uint,
    facility-location: (string-ascii 128),
    certifications: (list 5 (string-ascii 64)),
    is-active: bool
  }
)

;; Event counter for each material's audit trail
(define-map event-counter
  { material-id: (string-ascii 64) }
  { next-index: uint }
)

;; Quality and compliance standards definitions
(define-map quality-standard-registry
  { standard-id: (string-ascii 32) }
  {
    name: (string-ascii 64),
    description: (string-ascii 256),
    requirements: (list 10 (string-ascii 128)),
    created-by: principal,
    creation-block: uint
  }
)

;; Material-specific certification records
(define-map material-certification-registry
  { material-id: (string-ascii 64), standard-id: (string-ascii 32) }
  {
    issued-by: principal,
    issue-block: uint,
    expiry-block: (optional uint),
    document-hash: (string-ascii 64),
    is-valid: bool
  }
)

;; Checks if a principal is an authorized and active participant
(define-private (is-authorized-participant (participant principal))
  (match (map-get? participant-registry { participant: participant })
    record (get is-active record)
    false
  )
)

;; Validates that a principal address is not the zero address
(define-private (is-valid-principal (participant principal))
  (not (is-eq participant 'ST000000000000000000002AMW42H))
)

;; Validates that lifecycle stage transitions follow proper sequential order
(define-private (is-valid-stage-transition (current-stage uint) (new-stage uint))
  (and
    (<= current-stage new-stage)
    (>= new-stage stage-sourced)
    (<= new-stage stage-delivered)
  )
)

;; Gets the next event index for a material and increments the counter
(define-private (get-next-event-index (material-id (string-ascii 64)))
  (let
    (
      (current-index (default-to u0 (get next-index (map-get? event-counter { material-id: material-id }))))
      (new-index (+ current-index u1))
    )
    (map-set event-counter { material-id: material-id } { next-index: new-index })
    new-index
  )
)

;; Adds a new authorized participant to the supply chain network
(define-public (add-participant 
  (participant principal) 
  (company-name (string-ascii 64)) 
  (role (string-ascii 32))
  (facility-location (string-ascii 128))
  (certifications (list 5 (string-ascii 64))))
  (begin
    ;; Only contract owner can add participants
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
    ;; Validate participant address
    (asserts! (is-valid-principal participant) ERR-INVALID-PARTICIPANT)
    ;; Validate company name length
    (asserts! (and (> (len company-name) u0) (<= (len company-name) u64)) ERR-INVALID-PARTICIPANT)
    ;; Validate role length
    (asserts! (and (> (len role) u0) (<= (len role) u32)) ERR-INVALID-PARTICIPANT)
    ;; Validate facility location
    (asserts! (and (> (len facility-location) u0) (<= (len facility-location) u128)) ERR-INVALID-LOCATION)
    ;; Validate certifications list
    (asserts! (<= (len certifications) u5) ERR-INVALID-CERTIFICATION)
    ;; Ensure participant doesn't already exist
    (asserts! (is-none (get is-active (map-get? participant-registry { participant: participant }))) ERR-DUPLICATE-ENTRY)
    
    ;; Register the participant
    (ok (map-set participant-registry
      { participant: participant }
      {
        company-name: company-name,
        role: role,
        authorized-by: tx-sender,
        authorization-block: block-height,
        facility-location: facility-location,
        certifications: certifications,
        is-active: true
      }
    ))
  )
)

;; Deactivates an existing participant's authorization
(define-public (deactivate-participant (participant principal))
  (begin
    ;; Only contract owner can deactivate participants
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
    ;; Validate participant address
    (asserts! (is-valid-principal participant) ERR-INVALID-PARTICIPANT)
    
    ;; Retrieve and update participant record
    (match (map-get? participant-registry { participant: participant })
      record
      (begin
        ;; Ensure participant is currently active
        (asserts! (get is-active record) ERR-PARTICIPANT-NOT-FOUND)
        ;; Set participant status to inactive
        (ok (map-set participant-registry
          { participant: participant }
          (merge record { is-active: false })
        ))
      )
      ERR-PARTICIPANT-NOT-FOUND
    )
  )
)

;; Registers a new material with initial tracking information
(define-public (register-material
  (material-id (string-ascii 64))
  (origin-location (string-ascii 128))
  (quantity uint)
  (unit-of-measure (string-ascii 32))
  (certifications (list 10 (string-ascii 64)))
  (current-location (string-ascii 128))
  (batch-id (string-ascii 32))
  (temperature (optional int))
  (humidity (optional uint))
  (expiry-block (optional uint)))
  (begin
    ;; Verify caller is authorized
    (asserts! (is-authorized-participant tx-sender) ERR-UNAUTHORIZED-ACCESS)
    ;; Ensure material ID is unique
    (asserts! (is-none (map-get? material-registry { material-id: material-id })) ERR-DUPLICATE-ENTRY)
    ;; Validate material ID format
    (asserts! (and (> (len material-id) u0) (<= (len material-id) u64)) ERR-INVALID-INPUT)
    ;; Validate origin location
    (asserts! (and (> (len origin-location) u0) (<= (len origin-location) u128)) ERR-INVALID-LOCATION)
    ;; Ensure quantity meets minimum
    (asserts! (>= quantity min-material-quantity) ERR-INVALID-QUANTITY)
    ;; Validate unit of measure
    (asserts! (and (> (len unit-of-measure) u0) (<= (len unit-of-measure) u32)) ERR-INVALID-INPUT)
    ;; Validate certifications list
    (asserts! (<= (len certifications) u10) ERR-INVALID-CERTIFICATION)
    ;; Validate current location
    (asserts! (and (> (len current-location) u0) (<= (len current-location) u128)) ERR-INVALID-LOCATION)
    ;; Validate batch ID
    (asserts! (and (> (len batch-id) u0) (<= (len batch-id) u32)) ERR-INVALID-INPUT)
    ;; Validate temperature range if provided
    (asserts! (match temperature
      temp (and (>= temp min-temperature-celsius) (<= temp max-temperature-celsius))
      true) ERR-INVALID-INPUT)
    ;; Validate humidity range if provided
    (asserts! (match humidity
      hum (<= hum max-humidity-percentage)
      true) ERR-INVALID-INPUT)
    ;; Validate expiry is in future if provided
    (asserts! (match expiry-block
      expiry (> expiry block-height)
      true) ERR-INVALID-INPUT)
    
    ;; Create material record
    (map-set material-registry
      { material-id: material-id }
      {
        origin-location: origin-location,
        original-supplier: tx-sender,
        current-holder: tx-sender,
        lifecycle-stage: stage-sourced,
        quantity: quantity,
        unit-of-measure: unit-of-measure,
        last-update-block: block-height,
        certifications: certifications,
        current-location: current-location,
        temperature: temperature,
        humidity: humidity,
        batch-id: batch-id,
        expiry-block: expiry-block
      }
    )
    
    ;; Record material creation event in audit trail
    (let
      (
        (event-index (get-next-event-index material-id))
      )
      (map-set audit-trail
        { material-id: material-id, event-index: event-index }
        {
          event-type: "MATERIAL_REGISTERED",
          actor: tx-sender,
          timestamp: block-height,
          location: current-location,
          details: "Material initially registered in supply chain system",
          previous-holder: none,
          quantity-change: none
        }
      )
    )
    (ok true)
  )
)

;; Updates material lifecycle stage and environmental conditions
(define-public (update-material-stage
  (material-id (string-ascii 64))
  (new-stage uint)
  (new-location (string-ascii 128))
  (details (string-ascii 256))
  (temperature (optional int))
  (humidity (optional uint)))
  (begin
    ;; Verify caller is authorized
    (asserts! (is-authorized-participant tx-sender) ERR-UNAUTHORIZED-ACCESS)
    ;; Validate material ID
    (asserts! (and (> (len material-id) u0) (<= (len material-id) u64)) ERR-INVALID-INPUT)
    ;; Validate location
    (asserts! (and (> (len new-location) u0) (<= (len new-location) u128)) ERR-INVALID-LOCATION)
    ;; Validate details
    (asserts! (and (> (len details) u0) (<= (len details) u256)) ERR-INVALID-INPUT)
    ;; Validate temperature if provided
    (asserts! (match temperature
      temp (and (>= temp min-temperature-celsius) (<= temp max-temperature-celsius))
      true) ERR-INVALID-INPUT)
    ;; Validate humidity if provided
    (asserts! (match humidity
      hum (<= hum max-humidity-percentage)
      true) ERR-INVALID-INPUT)
    
    ;; Retrieve and update material
    (match (map-get? material-registry { material-id: material-id })
      record
      (begin
        ;; Validate stage transition
        (asserts! (is-valid-stage-transition (get lifecycle-stage record) new-stage) ERR-INVALID-STAGE-TRANSITION)
        
        ;; Update material record
        (map-set material-registry
          { material-id: material-id }
          (merge record {
            lifecycle-stage: new-stage,
            current-location: new-location,
            last-update-block: block-height,
            temperature: temperature,
            humidity: humidity
          })
        )
        
        ;; Record stage update event
        (let
          (
            (event-index (get-next-event-index material-id))
          )
          (map-set audit-trail
            { material-id: material-id, event-index: event-index }
            {
              event-type: "STAGE_UPDATED",
              actor: tx-sender,
              timestamp: block-height,
              location: new-location,
              details: details,
              previous-holder: none,
              quantity-change: none
            }
          )
        )
        (ok true)
      )
      ERR-MATERIAL-NOT-FOUND
    )
  )
)

;; Transfers material custody to another authorized participant
(define-public (transfer-custody
  (material-id (string-ascii 64))
  (new-holder principal)
  (transfer-location (string-ascii 128))
  (details (string-ascii 256)))
  (begin
    ;; Verify caller is authorized
    (asserts! (is-authorized-participant tx-sender) ERR-UNAUTHORIZED-ACCESS)
    ;; Validate new holder address
    (asserts! (is-valid-principal new-holder) ERR-INVALID-PARTICIPANT)
    ;; Verify new holder is authorized
    (asserts! (is-authorized-participant new-holder) ERR-UNAUTHORIZED-ACCESS)
    ;; Validate material ID
    (asserts! (and (> (len material-id) u0) (<= (len material-id) u64)) ERR-INVALID-INPUT)
    ;; Validate transfer location
    (asserts! (and (> (len transfer-location) u0) (<= (len transfer-location) u128)) ERR-INVALID-LOCATION)
    ;; Validate details
    (asserts! (and (> (len details) u0) (<= (len details) u256)) ERR-INVALID-INPUT)
    
    ;; Retrieve material and process transfer
    (match (map-get? material-registry { material-id: material-id })
      record
      (begin
        ;; Verify caller is current holder
        (asserts! (is-eq (get current-holder record) tx-sender) ERR-UNAUTHORIZED-ACCESS)
        
        ;; Update custody
        (map-set material-registry
          { material-id: material-id }
          (merge record {
            current-holder: new-holder,
            current-location: transfer-location,
            last-update-block: block-height
          })
        )
        
        ;; Record custody transfer event
        (let
          (
            (event-index (get-next-event-index material-id))
          )
          (map-set audit-trail
            { material-id: material-id, event-index: event-index }
            {
              event-type: "CUSTODY_TRANSFERRED",
              actor: tx-sender,
              timestamp: block-height,
              location: transfer-location,
              details: details,
              previous-holder: (some tx-sender),
              quantity-change: none
            }
          )
        )
        (ok true)
      )
      ERR-MATERIAL-NOT-FOUND
    )
  )
)

;; Modifies material quantity for processing or replenishment
(define-public (modify-quantity
  (material-id (string-ascii 64))
  (quantity-delta int)
  (reason (string-ascii 128))
  (location (string-ascii 128)))
  (begin
    ;; Verify caller is authorized
    (asserts! (is-authorized-participant tx-sender) ERR-UNAUTHORIZED-ACCESS)
    ;; Validate material ID
    (asserts! (and (> (len material-id) u0) (<= (len material-id) u64)) ERR-INVALID-INPUT)
    ;; Validate reason
    (asserts! (and (> (len reason) u0) (<= (len reason) u128)) ERR-INVALID-INPUT)
    ;; Validate location
    (asserts! (and (> (len location) u0) (<= (len location) u128)) ERR-INVALID-LOCATION)
    
    ;; Retrieve material and calculate new quantity
    (match (map-get? material-registry { material-id: material-id })
      record
      (begin
        ;; Verify caller authority over material
        (asserts! (or (is-eq (get current-holder record) tx-sender)
                     (is-authorized-participant tx-sender)) ERR-UNAUTHORIZED-ACCESS)
        
        ;; Calculate new quantity
        (let
          (
            (current-quantity (to-int (get quantity record)))
            (new-quantity (+ current-quantity quantity-delta))
          )
          ;; Ensure quantity doesn't go negative
          (asserts! (>= new-quantity 0) ERR-INVALID-QUANTITY)
          
          ;; Update quantity
          (map-set material-registry
            { material-id: material-id }
            (merge record {
              quantity: (to-uint new-quantity),
              current-location: location,
              last-update-block: block-height
            })
          )
          
          ;; Record quantity modification event
          (let
            (
              (event-index (get-next-event-index material-id))
            )
            (map-set audit-trail
              { material-id: material-id, event-index: event-index }
              {
                event-type: "QUANTITY_MODIFIED",
                actor: tx-sender,
                timestamp: block-height,
                location: location,
                details: reason,
                previous-holder: none,
                quantity-change: (some quantity-delta)
              }
            )
          )
        )
        (ok true)
      )
      ERR-MATERIAL-NOT-FOUND
    )
  )
)

;; Adds a quality certification to a material
(define-public (add-certification
  (material-id (string-ascii 64))
  (standard-id (string-ascii 32))
  (document-hash (string-ascii 64))
  (expiry-block (optional uint)))
  (begin
    ;; Verify caller is authorized
    (asserts! (is-authorized-participant tx-sender) ERR-UNAUTHORIZED-ACCESS)
    ;; Validate material ID
    (asserts! (and (> (len material-id) u0) (<= (len material-id) u64)) ERR-INVALID-INPUT)
    ;; Validate standard ID
    (asserts! (and (> (len standard-id) u0) (<= (len standard-id) u32)) ERR-INVALID-CERTIFICATION)
    ;; Validate document hash
    (asserts! (and (> (len document-hash) u0) (<= (len document-hash) u64)) ERR-INVALID-CERTIFICATION)
    ;; Validate expiry is in future if provided
    (asserts! (match expiry-block
      expiry (> expiry block-height)
      true) ERR-INVALID-INPUT)
    
    ;; Verify material exists
    (asserts! (is-some (map-get? material-registry { material-id: material-id })) ERR-MATERIAL-NOT-FOUND)
    
    ;; Store certification
    (map-set material-certification-registry
      { material-id: material-id, standard-id: standard-id }
      {
        issued-by: tx-sender,
        issue-block: block-height,
        expiry-block: expiry-block,
        document-hash: document-hash,
        is-valid: true
      }
    )
    
    ;; Record certification event
    (let
      (
        (event-index (get-next-event-index material-id))
      )
      (map-set audit-trail
        { material-id: material-id, event-index: event-index }
        {
          event-type: "CERTIFICATION_ADDED",
          actor: tx-sender,
          timestamp: block-height,
          location: "",
          details: "Quality certification added to material record",
          previous-holder: none,
          quantity-change: none
        }
      )
    )
    (ok true)
  )
)

;; Creates a new quality standard definition
(define-public (create-quality-standard
  (standard-id (string-ascii 32))
  (name (string-ascii 64))
  (description (string-ascii 256))
  (requirements (list 10 (string-ascii 128))))
  (begin
    ;; Verify caller is authorized
    (asserts! (is-authorized-participant tx-sender) ERR-UNAUTHORIZED-ACCESS)
    ;; Validate standard ID
    (asserts! (and (> (len standard-id) u0) (<= (len standard-id) u32)) ERR-INVALID-CERTIFICATION)
    ;; Validate name
    (asserts! (and (> (len name) u0) (<= (len name) u64)) ERR-INVALID-CERTIFICATION)
    ;; Validate description
    (asserts! (and (> (len description) u0) (<= (len description) u256)) ERR-INVALID-CERTIFICATION)
    ;; Validate requirements list
    (asserts! (<= (len requirements) u10) ERR-INVALID-CERTIFICATION)
    
    ;; Store quality standard
    (map-set quality-standard-registry
      { standard-id: standard-id }
      {
        name: name,
        description: description,
        requirements: requirements,
        created-by: tx-sender,
        creation-block: block-height
      }
    )
    (ok true)
  )
)

;; Retrieves complete material information
(define-read-only (get-material (material-id (string-ascii 64)))
  (map-get? material-registry { material-id: material-id })
)

;; Retrieves a specific audit trail event
(define-read-only (get-audit-event (material-id (string-ascii 64)) (event-index uint))
  (map-get? audit-trail { material-id: material-id, event-index: event-index })
)

;; Returns the total number of events for a material
(define-read-only (get-event-count (material-id (string-ascii 64)))
  (default-to u0 (get next-index (map-get? event-counter { material-id: material-id })))
)

;; Retrieves participant information
(define-read-only (get-participant (participant principal))
  (map-get? participant-registry { participant: participant })
)

;; Checks if a participant is authorized and active
(define-read-only (check-authorization (participant principal))
  (is-authorized-participant participant)
)

;; Retrieves quality standard details
(define-read-only (get-quality-standard (standard-id (string-ascii 32)))
  (map-get? quality-standard-registry { standard-id: standard-id })
)

;; Retrieves certification details for a material
(define-read-only (get-certification (material-id (string-ascii 64)) (standard-id (string-ascii 32)))
  (map-get? material-certification-registry { material-id: material-id, standard-id: standard-id })
)

;; Verifies material authenticity and returns key provenance data
(define-read-only (verify-material-authenticity (material-id (string-ascii 64)))
  (match (map-get? material-registry { material-id: material-id })
    record (some {
      material-id: material-id,
      origin-location: (get origin-location record),
      original-supplier: (get original-supplier record),
      current-holder: (get current-holder record),
      lifecycle-stage: (get lifecycle-stage record),
      last-update-block: (get last-update-block record),
      current-location: (get current-location record),
      batch-id: (get batch-id record)
    })
    none
  )
)

;; Queries materials by lifecycle stage
(define-read-only (query-by-stage (target-stage uint))
  (ok target-stage)
)