;; Commercial Kitchen Pest Control Monitoring
;; Manages service scheduling, trap monitoring, treatment documentation, and compliance tracking

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-role (err u105))

;; Data Variables
(define-data-var facility-counter uint u0)
(define-data-var service-counter uint u0)
(define-data-var trap-counter uint u0)
(define-data-var treatment-counter uint u0)
(define-data-var activity-counter uint u0)

;; Status Constants
(define-constant status-scheduled u1)
(define-constant status-completed u2)
(define-constant status-cancelled u3)
(define-constant status-active u4)
(define-constant status-inactive u5)

;; Role Constants
(define-constant role-facility-manager u1)
(define-constant role-technician u2)
(define-constant role-inspector u3)

;; Activity Level Constants
(define-constant activity-none u0)
(define-constant activity-low u1)
(define-constant activity-moderate u2)
(define-constant activity-high u3)

;; Data Maps

;; Facilities
(define-map facilities
  { facility-id: uint }
  {
    name: (string-ascii 200),
    address: (string-ascii 300),
    manager: principal,
    service-provider: (string-ascii 150),
    service-frequency: uint,
    last-service-date: uint,
    next-service-date: uint,
    compliance-status: bool,
    created-at: uint
  }
)

;; Service Records
(define-map service-records
  { service-id: uint }
  {
    facility-id: uint,
    scheduled-date: uint,
    completed-date: (optional uint),
    technician: principal,
    service-type: (string-ascii 100),
    findings: (string-ascii 500),
    recommendations: (string-ascii 500),
    status: uint,
    created-at: uint
  }
)

;; Trap Stations
(define-map trap-stations
  { trap-id: uint }
  {
    facility-id: uint,
    location: (string-ascii 200),
    trap-type: (string-ascii 100),
    installation-date: uint,
    last-inspection-date: uint,
    last-activity-level: uint,
    status: uint,
    maintenance-required: bool
  }
)

;; Treatment Records
(define-map treatment-records
  { treatment-id: uint }
  {
    service-id: uint,
    facility-id: uint,
    treatment-date: uint,
    treatment-type: (string-ascii 150),
    epa-reg-number: (optional (string-ascii 50)),
    application-area: (string-ascii 200),
    target-pest: (string-ascii 100),
    technician: principal,
    notes: (string-ascii 400)
  }
)

;; Activity Logs
(define-map activity-logs
  { activity-id: uint }
  {
    facility-id: uint,
    trap-id: (optional uint),
    activity-date: uint,
    pest-type: (string-ascii 100),
    activity-level: uint,
    location: (string-ascii 200),
    reported-by: principal,
    notes: (string-ascii 300)
  }
)

;; Staff Roles
(define-map staff-roles
  { staff-member: principal }
  { role: uint, facility-id: (optional uint), certified: bool, active: bool }
)

;; Facility Service List
(define-map facility-services
  { facility-id: uint }
  { service-ids: (list 100 uint) }
)

;; Facility Trap List
(define-map facility-traps
  { facility-id: uint }
  { trap-ids: (list 50 uint) }
)

;; Read-only Functions

(define-read-only (get-facility (facility-id uint))
  (map-get? facilities { facility-id: facility-id })
)

(define-read-only (get-service-record (service-id uint))
  (map-get? service-records { service-id: service-id })
)

(define-read-only (get-trap-station (trap-id uint))
  (map-get? trap-stations { trap-id: trap-id })
)

(define-read-only (get-treatment-record (treatment-id uint))
  (map-get? treatment-records { treatment-id: treatment-id })
)

(define-read-only (get-activity-log (activity-id uint))
  (map-get? activity-logs { activity-id: activity-id })
)

(define-read-only (get-staff-role (staff-member principal))
  (map-get? staff-roles { staff-member: staff-member })
)

(define-read-only (get-facility-counter)
  (var-get facility-counter)
)

(define-read-only (get-service-counter)
  (var-get service-counter)
)

(define-read-only (is-authorized (staff-member principal) (required-role uint))
  (match (map-get? staff-roles { staff-member: staff-member })
    staff-info (and (get active staff-info) (is-eq (get role staff-info) required-role))
    false
  )
)

;; Public Functions

;; Admin Functions

(define-public (assign-staff-role (staff-member principal) (role uint) (facility-id (optional uint)) (certified bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (or (is-eq role role-facility-manager)
                  (is-eq role role-technician)
                  (is-eq role role-inspector)) err-invalid-role)
    (ok (map-set staff-roles
      { staff-member: staff-member }
      { role: role, facility-id: facility-id, certified: certified, active: true }
    ))
  )
)

(define-public (deactivate-staff (staff-member principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (match (map-get? staff-roles { staff-member: staff-member })
      staff-info (ok (map-set staff-roles
        { staff-member: staff-member }
        (merge staff-info { active: false })
      ))
      err-not-found
    )
  )
)

;; Facility Management

(define-public (register-facility
  (name (string-ascii 200))
  (address (string-ascii 300))
  (service-provider (string-ascii 150))
  (service-frequency uint)
)
  (let
    (
      (new-facility-id (+ (var-get facility-counter) u1))
    )
    (asserts! (is-authorized tx-sender role-facility-manager) err-unauthorized)
    (var-set facility-counter new-facility-id)
    (map-set facilities
      { facility-id: new-facility-id }
      {
        name: name,
        address: address,
        manager: tx-sender,
        service-provider: service-provider,
        service-frequency: service-frequency,
        last-service-date: u0,
        next-service-date: u0,
        compliance-status: true,
        created-at: block-height
      }
    )
    (map-set facility-services { facility-id: new-facility-id } { service-ids: (list ) })
    (map-set facility-traps { facility-id: new-facility-id } { trap-ids: (list ) })
    (ok new-facility-id)
  )
)

(define-public (update-facility-compliance (facility-id uint) (compliance-status bool))
  (let
    (
      (facility (unwrap! (map-get? facilities { facility-id: facility-id }) err-not-found))
    )
    (asserts! (or (is-eq tx-sender (get manager facility))
                  (is-authorized tx-sender role-inspector)) err-unauthorized)
    (map-set facilities
      { facility-id: facility-id }
      (merge facility { compliance-status: compliance-status })
    )
    (ok true)
  )
)

;; Service Scheduling and Management

(define-public (schedule-service
  (facility-id uint)
  (scheduled-date uint)
  (technician principal)
  (service-type (string-ascii 100))
)
  (let
    (
      (facility (unwrap! (map-get? facilities { facility-id: facility-id }) err-not-found))
      (new-service-id (+ (var-get service-counter) u1))
    )
    (asserts! (or (is-eq tx-sender (get manager facility))
                  (is-authorized tx-sender role-technician)) err-unauthorized)
    (var-set service-counter new-service-id)
    (map-set service-records
      { service-id: new-service-id }
      {
        facility-id: facility-id,
        scheduled-date: scheduled-date,
        completed-date: none,
        technician: technician,
        service-type: service-type,
        findings: "",
        recommendations: "",
        status: status-scheduled,
        created-at: block-height
      }
    )
    (ok new-service-id)
  )
)

(define-public (complete-service
  (service-id uint)
  (findings (string-ascii 500))
  (recommendations (string-ascii 500))
)
  (let
    (
      (service (unwrap! (map-get? service-records { service-id: service-id }) err-not-found))
      (facility (unwrap! (map-get? facilities { facility-id: (get facility-id service) }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get technician service)) err-unauthorized)
    (map-set service-records
      { service-id: service-id }
      (merge service {
        completed-date: (some block-height),
        findings: findings,
        recommendations: recommendations,
        status: status-completed
      })
    )
    (map-set facilities
      { facility-id: (get facility-id service) }
      (merge facility {
        last-service-date: block-height,
        next-service-date: (+ block-height (get service-frequency facility))
      })
    )
    (ok true)
  )
)

;; Trap Station Management

(define-public (register-trap-station
  (facility-id uint)
  (location (string-ascii 200))
  (trap-type (string-ascii 100))
)
  (let
    (
      (facility (unwrap! (map-get? facilities { facility-id: facility-id }) err-not-found))
      (new-trap-id (+ (var-get trap-counter) u1))
    )
    (asserts! (or (is-eq tx-sender (get manager facility))
                  (is-authorized tx-sender role-technician)) err-unauthorized)
    (var-set trap-counter new-trap-id)
    (map-set trap-stations
      { trap-id: new-trap-id }
      {
        facility-id: facility-id,
        location: location,
        trap-type: trap-type,
        installation-date: block-height,
        last-inspection-date: block-height,
        last-activity-level: activity-none,
        status: status-active,
        maintenance-required: false
      }
    )
    (ok new-trap-id)
  )
)

(define-public (inspect-trap-station
  (trap-id uint)
  (activity-level uint)
  (maintenance-required bool)
)
  (let
    (
      (trap (unwrap! (map-get? trap-stations { trap-id: trap-id }) err-not-found))
    )
    (asserts! (is-authorized tx-sender role-technician) err-unauthorized)
    (map-set trap-stations
      { trap-id: trap-id }
      (merge trap {
        last-inspection-date: block-height,
        last-activity-level: activity-level,
        maintenance-required: maintenance-required
      })
    )
    (ok true)
  )
)

;; Treatment Documentation

(define-public (document-treatment
  (service-id uint)
  (treatment-type (string-ascii 150))
  (epa-reg-number (optional (string-ascii 50)))
  (application-area (string-ascii 200))
  (target-pest (string-ascii 100))
  (notes (string-ascii 400))
)
  (let
    (
      (service (unwrap! (map-get? service-records { service-id: service-id }) err-not-found))
      (new-treatment-id (+ (var-get treatment-counter) u1))
    )
    (asserts! (is-eq tx-sender (get technician service)) err-unauthorized)
    (var-set treatment-counter new-treatment-id)
    (map-set treatment-records
      { treatment-id: new-treatment-id }
      {
        service-id: service-id,
        facility-id: (get facility-id service),
        treatment-date: block-height,
        treatment-type: treatment-type,
        epa-reg-number: epa-reg-number,
        application-area: application-area,
        target-pest: target-pest,
        technician: tx-sender,
        notes: notes
      }
    )
    (ok new-treatment-id)
  )
)

;; Activity Logging

(define-public (log-pest-activity
  (facility-id uint)
  (trap-id (optional uint))
  (pest-type (string-ascii 100))
  (activity-level uint)
  (location (string-ascii 200))
  (notes (string-ascii 300))
)
  (let
    (
      (facility (unwrap! (map-get? facilities { facility-id: facility-id }) err-not-found))
      (new-activity-id (+ (var-get activity-counter) u1))
    )
    (asserts! (or (is-eq tx-sender (get manager facility))
                  (is-authorized tx-sender role-technician)) err-unauthorized)
    (var-set activity-counter new-activity-id)
    (map-set activity-logs
      { activity-id: new-activity-id }
      {
        facility-id: facility-id,
        trap-id: trap-id,
        activity-date: block-height,
        pest-type: pest-type,
        activity-level: activity-level,
        location: location,
        reported-by: tx-sender,
        notes: notes
      }
    )
    (ok new-activity-id)
  )
)

(define-public (deactivate-trap-station (trap-id uint))
  (let
    (
      (trap (unwrap! (map-get? trap-stations { trap-id: trap-id }) err-not-found))
      (facility (unwrap! (map-get? facilities { facility-id: (get facility-id trap) }) err-not-found))
    )
    (asserts! (or (is-eq tx-sender (get manager facility))
                  (is-authorized tx-sender role-technician)) err-unauthorized)
    (map-set trap-stations
      { trap-id: trap-id }
      (merge trap { status: status-inactive })
    )
    (ok true)
  )
)


;; title: pest-control-monitor
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

