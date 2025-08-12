;; Chemical Neutralization Oversight Contract
;; Ensures safe treatment and disposal of hazardous household chemicals

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-INVALID-INPUT (err u301))
(define-constant ERR-DISPOSAL-NOT-FOUND (err u302))
(define-constant ERR-FACILITY-NOT-CERTIFIED (err u303))
(define-constant ERR-INVALID-CHEMICAL-TYPE (err u304))

;; Data Variables
(define-data-var next-disposal-id uint u1)
(define-data-var total-chemicals-processed uint u0)
(define-data-var total-facilities-certified uint u0)

;; Data Maps
(define-map chemical-disposals
  { disposal-id: uint }
  {
    chemical-type: (string-ascii 50),
    quantity: uint,
    disposal-method: (string-ascii 50),
    facility-operator: principal,
    safety-rating: uint,
    compliance-status: (string-ascii 20),
    processed-at: uint,
    verified-by: (optional principal)
  }
)

(define-map certified-facilities
  { facility: principal }
  {
    facility-name: (string-ascii 100),
    certification-level: uint,
    specializations: (list 10 (string-ascii 50)),
    safety-record: uint,
    last-inspection: uint,
    active: bool
  }
)

(define-map chemical-protocols
  { chemical-type: (string-ascii 50) }
  {
    required-method: (string-ascii 50),
    safety-requirements: (list 5 (string-ascii 100)),
    minimum-certification: uint,
    special-handling: bool
  }
)

(define-map safety-inspectors
  { inspector: principal }
  {
    certified: bool,
    specializations: (list 5 (string-ascii 50)),
    inspection-count: uint,
    last-active: uint
  }
)

(define-map compliance-reports
  { report-id: uint }
  {
    facility: principal,
    inspector: principal,
    compliance-score: uint,
    violations: (list 10 (string-ascii 100)),
    recommendations: (list 10 (string-ascii 100)),
    report-date: uint,
    follow-up-required: bool
  }
)

(define-data-var next-report-id uint u1)

;; Authorization Functions
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-certified-facility)
  (match (map-get? certified-facilities { facility: tx-sender })
    facility-data (get active facility-data)
    false
  )
)

(define-private (is-certified-inspector)
  (default-to false (get certified (map-get? safety-inspectors { inspector: tx-sender })))
)

;; Public Functions

;; Certify disposal facility
(define-public (certify-facility
  (facility principal)
  (facility-name (string-ascii 100))
  (certification-level uint)
  (specializations (list 10 (string-ascii 50))))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= certification-level u1) (<= certification-level u5)) ERR-INVALID-INPUT)

    (map-set certified-facilities
      { facility: facility }
      {
        facility-name: facility-name,
        certification-level: certification-level,
        specializations: specializations,
        safety-record: u100,
        last-inspection: block-height,
        active: true
      }
    )

    (var-set total-facilities-certified (+ (var-get total-facilities-certified) u1))

    (print { event: "facility-certified", facility: facility, level: certification-level })
    (ok true)
  )
)

;; Add safety inspector
(define-public (add-inspector
  (inspector principal)
  (specializations (list 5 (string-ascii 50))))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)

    (map-set safety-inspectors
      { inspector: inspector }
      {
        certified: true,
        specializations: specializations,
        inspection-count: u0,
        last-active: block-height
      }
    )

    (print { event: "inspector-added", inspector: inspector })
    (ok true)
  )
)

;; Define chemical disposal protocol
(define-public (define-protocol
  (chemical-type (string-ascii 50))
  (required-method (string-ascii 50))
  (safety-requirements (list 5 (string-ascii 100)))
  (minimum-certification uint)
  (special-handling bool))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (<= minimum-certification u5) ERR-INVALID-INPUT)

    (map-set chemical-protocols
      { chemical-type: chemical-type }
      {
        required-method: required-method,
        safety-requirements: safety-requirements,
        minimum-certification: minimum-certification,
        special-handling: special-handling
      }
    )

    (print { event: "protocol-defined", chemical-type: chemical-type })
    (ok true)
  )
)

;; Report chemical disposal
(define-public (report-disposal
  (chemical-type (string-ascii 50))
  (quantity uint)
  (disposal-method (string-ascii 50))
  (safety-rating uint))
  (let
    (
      (disposal-id (var-get next-disposal-id))
      (facility-data (unwrap! (map-get? certified-facilities { facility: tx-sender }) ERR-FACILITY-NOT-CERTIFIED))
      (protocol (map-get? chemical-protocols { chemical-type: chemical-type }))
    )
    (asserts! (is-certified-facility) ERR-NOT-AUTHORIZED)
    (asserts! (> quantity u0) ERR-INVALID-INPUT)
    (asserts! (and (>= safety-rating u1) (<= safety-rating u10)) ERR-INVALID-INPUT)

    ;; Validate protocol compliance if protocol exists
    (match protocol
      protocol-data (asserts! (>= (get certification-level facility-data) (get minimum-certification protocol-data)) ERR-FACILITY-NOT-CERTIFIED)
      true
    )

    (map-set chemical-disposals
      { disposal-id: disposal-id }
      {
        chemical-type: chemical-type,
        quantity: quantity,
        disposal-method: disposal-method,
        facility-operator: tx-sender,
        safety-rating: safety-rating,
        compliance-status: "pending-verification",
        processed-at: block-height,
        verified-by: none
      }
    )

    (var-set next-disposal-id (+ disposal-id u1))
    (var-set total-chemicals-processed (+ (var-get total-chemicals-processed) quantity))

    (print { event: "disposal-reported", disposal-id: disposal-id, chemical-type: chemical-type })
    (ok disposal-id)
  )
)

;; Verify disposal compliance
(define-public (verify-disposal (disposal-id uint) (compliant bool))
  (let
    (
      (disposal-data (unwrap! (map-get? chemical-disposals { disposal-id: disposal-id }) ERR-DISPOSAL-NOT-FOUND))
    )
    (asserts! (is-certified-inspector) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get compliance-status disposal-data) "pending-verification") ERR-INVALID-INPUT)

    (map-set chemical-disposals
      { disposal-id: disposal-id }
      (merge disposal-data {
        compliance-status: (if compliant "compliant" "non-compliant"),
        verified-by: (some tx-sender)
      })
    )

    ;; Update inspector activity
    (match (map-get? safety-inspectors { inspector: tx-sender })
      inspector-data (map-set safety-inspectors
        { inspector: tx-sender }
        (merge inspector-data {
          inspection-count: (+ (get inspection-count inspector-data) u1),
          last-active: block-height
        })
      )
      false
    )

    (print { event: "disposal-verified", disposal-id: disposal-id, compliant: compliant })
    (ok true)
  )
)

;; Submit compliance report
(define-public (submit-compliance-report
  (facility principal)
  (compliance-score uint)
  (violations (list 10 (string-ascii 100)))
  (recommendations (list 10 (string-ascii 100)))
  (follow-up-required bool))
  (let
    (
      (report-id (var-get next-report-id))
    )
    (asserts! (is-certified-inspector) ERR-NOT-AUTHORIZED)
    (asserts! (<= compliance-score u100) ERR-INVALID-INPUT)

    (map-set compliance-reports
      { report-id: report-id }
      {
        facility: facility,
        inspector: tx-sender,
        compliance-score: compliance-score,
        violations: violations,
        recommendations: recommendations,
        report-date: block-height,
        follow-up-required: follow-up-required
      }
    )

    ;; Update facility safety record
    (match (map-get? certified-facilities { facility: facility })
      facility-data (map-set certified-facilities
        { facility: facility }
        (merge facility-data {
          safety-record: compliance-score,
          last-inspection: block-height
        })
      )
      false
    )

    (var-set next-report-id (+ report-id u1))

    (print { event: "compliance-report-submitted", report-id: report-id, facility: facility })
    (ok report-id)
  )
)

;; Read-only Functions

;; Get disposal details
(define-read-only (get-disposal (disposal-id uint))
  (map-get? chemical-disposals { disposal-id: disposal-id })
)

;; Get facility certification
(define-read-only (get-facility-certification (facility principal))
  (map-get? certified-facilities { facility: facility })
)

;; Get chemical protocol
(define-read-only (get-chemical-protocol (chemical-type (string-ascii 50)))
  (map-get? chemical-protocols { chemical-type: chemical-type })
)

;; Get compliance report
(define-read-only (get-compliance-report (report-id uint))
  (map-get? compliance-reports { report-id: report-id })
)

;; Get inspector details
(define-read-only (get-inspector (inspector principal))
  (map-get? safety-inspectors { inspector: inspector })
)

;; Get contract statistics
(define-read-only (get-neutralization-stats)
  {
    total-chemicals-processed: (var-get total-chemicals-processed),
    total-facilities-certified: (var-get total-facilities-certified),
    next-disposal-id: (var-get next-disposal-id),
    next-report-id: (var-get next-report-id)
  }
)
