;; Nursing Home Quality Monitoring Contract
;; Track facility inspections, monitor staffing levels, document complaints, measure quality indicators, and ensure regulatory compliance

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-facility-not-found (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-inspection-not-found (err u105))
(define-constant err-complaint-not-found (err u106))
(define-constant err-metric-not-found (err u107))

;; Data Variables
(define-data-var facility-id-nonce uint u0)
(define-data-var inspection-id-nonce uint u0)
(define-data-var complaint-id-nonce uint u0)
(define-data-var metric-id-nonce uint u0)

;; Data Maps

;; Facility Registration
(define-map facilities
    { facility-id: uint }
    {
        name: (string-ascii 100),
        address: (string-ascii 150),
        license-number: (string-ascii 50),
        capacity: uint,
        current-occupancy: uint,
        administrator: principal,
        certified: bool,
        certification-date: uint,
        created-at: uint
    }
)

;; Inspection Records
(define-map inspections
    { inspection-id: uint }
    {
        facility-id: uint,
        inspector: principal,
        inspection-type: (string-ascii 20),
        inspection-date: uint,
        score: uint,
        violations-found: uint,
        corrective-action-required: bool,
        follow-up-date: uint,
        notes: (string-ascii 500),
        status: (string-ascii 20)
    }
)

;; Staffing Records
(define-map staffing-records
    { facility-id: uint, record-date: uint }
    {
        total-staff: uint,
        total-residents: uint,
        rn-count: uint,
        lpn-count: uint,
        cna-count: uint,
        ratio-score: uint,
        shift-type: (string-ascii 20),
        recorded-by: principal
    }
)

;; Complaint System
(define-map complaints
    { complaint-id: uint }
    {
        facility-id: uint,
        complainant: (optional principal),
        complaint-type: (string-ascii 50),
        severity: uint,
        description: (string-ascii 500),
        filed-date: uint,
        investigation-status: (string-ascii 20),
        resolved: bool,
        resolution-date: (optional uint),
        resolution-notes: (optional (string-ascii 500))
    }
)

;; Quality Metrics
(define-map quality-metrics
    { metric-id: uint }
    {
        facility-id: uint,
        metric-type: (string-ascii 50),
        measurement-date: uint,
        value: uint,
        target: uint,
        meets-standard: bool,
        recorded-by: principal,
        notes: (string-ascii 300)
    }
)

;; Authorization Maps
(define-map inspectors principal bool)
(define-map facility-admins principal uint)

;; Read-only functions

(define-read-only (get-facility (facility-id uint))
    (map-get? facilities { facility-id: facility-id })
)

(define-read-only (get-inspection (inspection-id uint))
    (map-get? inspections { inspection-id: inspection-id })
)

(define-read-only (get-staffing-record (facility-id uint) (record-date uint))
    (map-get? staffing-records { facility-id: facility-id, record-date: record-date })
)

(define-read-only (get-complaint (complaint-id uint))
    (map-get? complaints { complaint-id: complaint-id })
)

(define-read-only (get-quality-metric (metric-id uint))
    (map-get? quality-metrics { metric-id: metric-id })
)

(define-read-only (is-inspector (address principal))
    (default-to false (map-get? inspectors address))
)

(define-read-only (get-facility-for-admin (admin principal))
    (map-get? facility-admins admin)
)

(define-read-only (get-facility-id-nonce)
    (var-get facility-id-nonce)
)

(define-read-only (get-inspection-id-nonce)
    (var-get inspection-id-nonce)
)

(define-read-only (get-complaint-id-nonce)
    (var-get complaint-id-nonce)
)

(define-read-only (get-metric-id-nonce)
    (var-get metric-id-nonce)
)

;; Authorization functions

(define-public (add-inspector (inspector principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set inspectors inspector true))
    )
)

(define-public (remove-inspector (inspector principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-delete inspectors inspector))
    )
)

;; Facility Management

(define-public (register-facility 
    (name (string-ascii 100))
    (address (string-ascii 150))
    (license-number (string-ascii 50))
    (capacity uint)
    (administrator principal))
    (let
        (
            (new-facility-id (+ (var-get facility-id-nonce) u1))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> capacity u0) err-invalid-input)
        (map-set facilities
            { facility-id: new-facility-id }
            {
                name: name,
                address: address,
                license-number: license-number,
                capacity: capacity,
                current-occupancy: u0,
                administrator: administrator,
                certified: false,
                certification-date: u0,
                created-at: stacks-block-height
            }
        )
        (map-set facility-admins administrator new-facility-id)
        (var-set facility-id-nonce new-facility-id)
        (ok new-facility-id)
    )
)

(define-public (update-facility-certification (facility-id uint) (certified bool))
    (let
        (
            (facility (unwrap! (get-facility facility-id) err-facility-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set facilities
            { facility-id: facility-id }
            (merge facility { 
                certified: certified,
                certification-date: stacks-block-height
            })
        )
        (ok true)
    )
)

(define-public (update-occupancy (facility-id uint) (new-occupancy uint))
    (let
        (
            (facility (unwrap! (get-facility facility-id) err-facility-not-found))
            (admin-facility-id (unwrap! (get-facility-for-admin tx-sender) err-not-authorized))
        )
        (asserts! (is-eq admin-facility-id facility-id) err-not-authorized)
        (asserts! (<= new-occupancy (get capacity facility)) err-invalid-input)
        (map-set facilities
            { facility-id: facility-id }
            (merge facility { current-occupancy: new-occupancy })
        )
        (ok true)
    )
)

;; Inspection Management

(define-public (record-inspection
    (facility-id uint)
    (inspection-type (string-ascii 20))
    (score uint)
    (violations-found uint)
    (corrective-action-required bool)
    (follow-up-date uint)
    (notes (string-ascii 500)))
    (let
        (
            (new-inspection-id (+ (var-get inspection-id-nonce) u1))
        )
        (asserts! (is-inspector tx-sender) err-not-authorized)
        (asserts! (is-some (get-facility facility-id)) err-facility-not-found)
        (asserts! (<= score u100) err-invalid-input)
        (map-set inspections
            { inspection-id: new-inspection-id }
            {
                facility-id: facility-id,
                inspector: tx-sender,
                inspection-type: inspection-type,
                inspection-date: stacks-block-height,
                score: score,
                violations-found: violations-found,
                corrective-action-required: corrective-action-required,
                follow-up-date: follow-up-date,
                notes: notes,
                status: "completed"
            }
        )
        (var-set inspection-id-nonce new-inspection-id)
        (ok new-inspection-id)
    )
)

(define-public (update-inspection-status (inspection-id uint) (new-status (string-ascii 20)))
    (let
        (
            (inspection (unwrap! (get-inspection inspection-id) err-inspection-not-found))
        )
        (asserts! (is-inspector tx-sender) err-not-authorized)
        (map-set inspections
            { inspection-id: inspection-id }
            (merge inspection { status: new-status })
        )
        (ok true)
    )
)

;; Staffing Management

(define-public (record-staffing
    (facility-id uint)
    (total-staff uint)
    (total-residents uint)
    (rn-count uint)
    (lpn-count uint)
    (cna-count uint)
    (shift-type (string-ascii 20)))
    (let
        (
            (facility (unwrap! (get-facility facility-id) err-facility-not-found))
            (admin-facility-id (unwrap! (get-facility-for-admin tx-sender) err-not-authorized))
            (ratio-score (if (> total-residents u0)
                (/ (* total-staff u100) total-residents)
                u0
            ))
        )
        (asserts! (is-eq admin-facility-id facility-id) err-not-authorized)
        (map-set staffing-records
            { facility-id: facility-id, record-date: stacks-block-height }
            {
                total-staff: total-staff,
                total-residents: total-residents,
                rn-count: rn-count,
                lpn-count: lpn-count,
                cna-count: cna-count,
                ratio-score: ratio-score,
                shift-type: shift-type,
                recorded-by: tx-sender
            }
        )
        (ok true)
    )
)

;; Complaint System

(define-public (file-complaint
    (facility-id uint)
    (complaint-type (string-ascii 50))
    (severity uint)
    (description (string-ascii 500))
    (anonymous bool))
    (let
        (
            (new-complaint-id (+ (var-get complaint-id-nonce) u1))
            (complainant (if anonymous none (some tx-sender)))
        )
        (asserts! (is-some (get-facility facility-id)) err-facility-not-found)
        (asserts! (<= severity u5) err-invalid-input)
        (asserts! (> severity u0) err-invalid-input)
        (map-set complaints
            { complaint-id: new-complaint-id }
            {
                facility-id: facility-id,
                complainant: complainant,
                complaint-type: complaint-type,
                severity: severity,
                description: description,
                filed-date: stacks-block-height,
                investigation-status: "pending",
                resolved: false,
                resolution-date: none,
                resolution-notes: none
            }
        )
        (var-set complaint-id-nonce new-complaint-id)
        (ok new-complaint-id)
    )
)

(define-public (update-complaint-status
    (complaint-id uint)
    (investigation-status (string-ascii 20)))
    (let
        (
            (complaint (unwrap! (get-complaint complaint-id) err-complaint-not-found))
        )
        (asserts! (is-inspector tx-sender) err-not-authorized)
        (map-set complaints
            { complaint-id: complaint-id }
            (merge complaint { investigation-status: investigation-status })
        )
        (ok true)
    )
)

(define-public (resolve-complaint
    (complaint-id uint)
    (resolution-notes (string-ascii 500)))
    (let
        (
            (complaint (unwrap! (get-complaint complaint-id) err-complaint-not-found))
        )
        (asserts! (is-inspector tx-sender) err-not-authorized)
        (map-set complaints
            { complaint-id: complaint-id }
            (merge complaint {
                resolved: true,
                resolution-date: (some stacks-block-height),
                resolution-notes: (some resolution-notes),
                investigation-status: "resolved"
            })
        )
        (ok true)
    )
)

;; Quality Metrics Management

(define-public (record-quality-metric
    (facility-id uint)
    (metric-type (string-ascii 50))
    (value uint)
    (target uint)
    (notes (string-ascii 300)))
    (let
        (
            (new-metric-id (+ (var-get metric-id-nonce) u1))
            (facility (unwrap! (get-facility facility-id) err-facility-not-found))
            (admin-facility-id (unwrap! (get-facility-for-admin tx-sender) err-not-authorized))
            (meets-standard (>= value target))
        )
        (asserts! (is-eq admin-facility-id facility-id) err-not-authorized)
        (map-set quality-metrics
            { metric-id: new-metric-id }
            {
                facility-id: facility-id,
                metric-type: metric-type,
                measurement-date: stacks-block-height,
                value: value,
                target: target,
                meets-standard: meets-standard,
                recorded-by: tx-sender,
                notes: notes
            }
        )
        (var-set metric-id-nonce new-metric-id)
        (ok new-metric-id)
    )
)

