;; Robotics Workflow Coordinator Contract
;; Coordinate industrial robotic systems and production workflows, optimize task allocation,
;; manage robot scheduling, prevent conflicts, and maximize manufacturing automation efficiency

;; ===========================
;; CONSTANTS
;; ===========================

;; Error codes
(define-constant ERR_UNAUTHORIZED (err u300))
(define-constant ERR_ROBOT_NOT_FOUND (err u301))
(define-constant ERR_TASK_NOT_FOUND (err u302))
(define-constant ERR_WORKFLOW_LOCKED (err u303))
(define-constant ERR_ROBOT_BUSY (err u304))
(define-constant ERR_INVALID_PRIORITY (err u305))
(define-constant ERR_RESOURCE_CONFLICT (err u306))
(define-constant ERR_CAPACITY_EXCEEDED (err u307))
(define-constant ERR_INVALID_COORDINATES (err u308))
(define-constant ERR_MAINTENANCE_MODE (err u309))

;; Contract owner
(define-constant CONTRACT_OWNER tx-sender)

;; Robot status constants
(define-constant STATUS_IDLE "IDLE")
(define-constant STATUS_WORKING "WORKING")
(define-constant STATUS_MAINTENANCE "MAINTENANCE")
(define-constant STATUS_ERROR "ERROR")
(define-constant STATUS_OFFLINE "OFFLINE")

;; Task priority levels
(define-constant PRIORITY_LOW u1)
(define-constant PRIORITY_NORMAL u2)
(define-constant PRIORITY_HIGH u3)
(define-constant PRIORITY_CRITICAL u4)

;; Workflow constraints
(define-constant MAX_ROBOTS_PER_CELL u20)
(define-constant MAX_TASKS_PER_ROBOT u10)
(define-constant MAX_COORDINATE_VALUE u10000)

;; ===========================
;; DATA STRUCTURES
;; ===========================

;; Robot registry and configuration
(define-map robots
  { robot-id: (string-ascii 20) }
  {
    owner: principal,
    robot-type: (string-ascii 30),
    capabilities: (list 10 (string-ascii 20)),
    position-x: uint,
    position-y: uint,
    position-z: uint,
    status: (string-ascii 12),
    current-task: (optional (string-ascii 30)),
    work-cell: (string-ascii 20),
    last-updated: uint,
    energy-level: uint,
    max-payload: uint
  }
)

;; Task definitions and assignments
(define-map tasks
  { task-id: (string-ascii 30) }
  {
    creator: principal,
    task-type: (string-ascii 30),
    description: (string-ascii 100),
    priority: uint,
    estimated-duration: uint,
    required-capabilities: (list 5 (string-ascii 20)),
    target-position-x: uint,
    target-position-y: uint,
    target-position-z: uint,
    assigned-robot: (optional (string-ascii 20)),
    status: (string-ascii 15),
    created-at: uint,
    started-at: (optional uint),
    completed-at: (optional uint),
    payload-weight: uint
  }
)

;; Work cell configurations
(define-map work-cells
  { cell-id: (string-ascii 20) }
  {
    manager: principal,
    cell-type: (string-ascii 30),
    max-robots: uint,
    active-robots: uint,
    cell-status: (string-ascii 15),
    safety-zones: (list 5 { x: uint, y: uint, z: uint, radius: uint }),
    production-target: uint,
    current-throughput: uint
  }
)

;; Workflow orchestration
(define-map workflows
  { workflow-id: (string-ascii 30) }
  {
    orchestrator: principal,
    workflow-name: (string-ascii 50),
    task-sequence: (list 20 (string-ascii 30)),
    current-step: uint,
    total-steps: uint,
    workflow-status: (string-ascii 15),
    start-time: (optional uint),
    estimated-completion: (optional uint),
    priority: uint
  }
)

;; Resource allocation tracking
(define-map resource-allocation
  { resource-id: (string-ascii 25) }
  {
    resource-type: (string-ascii 20),
    allocated-to: (optional (string-ascii 20)),
    allocation-start: (optional uint),
    allocation-duration: (optional uint),
    max-concurrent-users: uint,
    current-users: uint
  }
)

;; Performance metrics
(define-map performance-metrics
  { metric-id: (string-ascii 30) }
  {
    robot-id: (optional (string-ascii 20)),
    work-cell: (optional (string-ascii 20)),
    tasks-completed: uint,
    total-runtime: uint,
    efficiency-score: uint,
    error-count: uint,
    last-calculated: uint
  }
)

;; Authorized operators
(define-map authorized-operators principal bool)

;; Task queue by priority
(define-map task-queue
  { priority: uint, queue-position: uint }
  { task-id: (string-ascii 30) }
)

;; Queue counters for each priority level
(define-data-var queue-counter-p1 uint u0)
(define-data-var queue-counter-p2 uint u0)
(define-data-var queue-counter-p3 uint u0)
(define-data-var queue-counter-p4 uint u0)

;; ===========================
;; PRIVATE FUNCTIONS
;; ===========================

;; Check if caller is authorized
(define-private (is-authorized-operator (operator principal))
  (default-to false (map-get? authorized-operators operator))
)

;; Calculate distance between two 3D points
(define-private (calculate-distance (x1 uint) (y1 uint) (z1 uint) (x2 uint) (y2 uint) (z2 uint))
  (let (
    (dx (if (>= x1 x2) (- x1 x2) (- x2 x1)))
    (dy (if (>= y1 y2) (- y1 y2) (- y2 y1)))
    (dz (if (>= z1 z2) (- z1 z2) (- z2 z1)))
  )
    ;; Simplified 3D distance calculation (sum of absolute differences)
    (+ dx dy dz)
  )
)

;; Check if robot has required capability
(define-private (has-capability (capabilities (list 10 (string-ascii 20))) (required (string-ascii 20)))
  (is-some (index-of capabilities required))
)

;; Validate coordinates are within bounds
(define-private (valid-coordinates (x uint) (y uint) (z uint))
  (and (<= x MAX_COORDINATE_VALUE) (<= y MAX_COORDINATE_VALUE) (<= z MAX_COORDINATE_VALUE))
)

;; Get next queue position for priority level
(define-private (get-next-queue-position (priority uint))
  (if (is-eq priority PRIORITY_CRITICAL)
    (let ((counter (var-get queue-counter-p4)))
      (var-set queue-counter-p4 (+ counter u1))
      counter
    )
    (if (is-eq priority PRIORITY_HIGH)
      (let ((counter (var-get queue-counter-p3)))
        (var-set queue-counter-p3 (+ counter u1))
        counter
      )
      (if (is-eq priority PRIORITY_NORMAL)
        (let ((counter (var-get queue-counter-p2)))
          (var-set queue-counter-p2 (+ counter u1))
          counter
        )
        (let ((counter (var-get queue-counter-p1)))
          (var-set queue-counter-p1 (+ counter u1))
          counter
        )
      )
    )
  )
)

;; ===========================
;; PUBLIC FUNCTIONS
;; ===========================

;; Register a new robot in the system
(define-public (register-robot
  (robot-id (string-ascii 20))
  (robot-type (string-ascii 30))
  (capabilities (list 10 (string-ascii 20)))
  (position-x uint)
  (position-y uint)
  (position-z uint)
  (work-cell (string-ascii 20))
  (max-payload uint)
)
  (begin
    ;; Verify authorization
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER)
                  (is-authorized-operator tx-sender)) ERR_UNAUTHORIZED)
    
    ;; Validate coordinates
    (asserts! (valid-coordinates position-x position-y position-z) ERR_INVALID_COORDINATES)
    
    ;; Register robot
    (map-set robots
      { robot-id: robot-id }
      {
        owner: tx-sender,
        robot-type: robot-type,
        capabilities: capabilities,
        position-x: position-x,
        position-y: position-y,
        position-z: position-z,
        status: STATUS_IDLE,
        current-task: none,
        work-cell: work-cell,
        last-updated: block-height,
        energy-level: u100,
        max-payload: max-payload
      }
    )
    
    ;; Initialize performance metrics
    (map-set performance-metrics
      { metric-id: robot-id }
      {
        robot-id: (some robot-id),
        work-cell: (some work-cell),
        tasks-completed: u0,
        total-runtime: u0,
        efficiency-score: u100,
        error-count: u0,
        last-calculated: block-height
      }
    )
    
    (ok robot-id)
  )
)

;; Create a new task
(define-public (create-task
  (task-id (string-ascii 30))
  (task-type (string-ascii 30))
  (description (string-ascii 100))
  (priority uint)
  (estimated-duration uint)
  (required-capabilities (list 5 (string-ascii 20)))
  (target-x uint)
  (target-y uint)
  (target-z uint)
  (payload-weight uint)
)
  (begin
    ;; Verify authorization
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER)
                  (is-authorized-operator tx-sender)) ERR_UNAUTHORIZED)
    
    ;; Validate priority
    (asserts! (and (>= priority PRIORITY_LOW) (<= priority PRIORITY_CRITICAL)) ERR_INVALID_PRIORITY)
    
    ;; Validate coordinates
    (asserts! (valid-coordinates target-x target-y target-z) ERR_INVALID_COORDINATES)
    
    ;; Create task
    (map-set tasks
      { task-id: task-id }
      {
        creator: tx-sender,
        task-type: task-type,
        description: description,
        priority: priority,
        estimated-duration: estimated-duration,
        required-capabilities: required-capabilities,
        target-position-x: target-x,
        target-position-y: target-y,
        target-position-z: target-z,
        assigned-robot: none,
        status: "PENDING",
        created-at: block-height,
        started-at: none,
        completed-at: none,
        payload-weight: payload-weight
      }
    )
    
    ;; Add to priority queue
    (let ((queue-pos (get-next-queue-position priority)))
      (map-set task-queue
        { priority: priority, queue-position: queue-pos }
        { task-id: task-id }
      )
    )
    
    (ok task-id)
  )
)

;; Assign task to optimal robot
(define-public (assign-task (task-id (string-ascii 30)) (robot-id (string-ascii 20)))
  (let (
    (task-data (unwrap! (map-get? tasks { task-id: task-id }) ERR_TASK_NOT_FOUND))
    (robot-data (unwrap! (map-get? robots { robot-id: robot-id }) ERR_ROBOT_NOT_FOUND))
  )
    ;; Verify authorization
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER)
                  (is-authorized-operator tx-sender)
                  (is-eq tx-sender (get owner robot-data))) ERR_UNAUTHORIZED)
    
    ;; Check robot availability
    (asserts! (is-eq (get status robot-data) STATUS_IDLE) ERR_ROBOT_BUSY)
    
    ;; Check payload capacity
    (asserts! (>= (get max-payload robot-data) (get payload-weight task-data)) ERR_CAPACITY_EXCEEDED)
    
    ;; Check robot is not in maintenance
    (asserts! (not (is-eq (get status robot-data) STATUS_MAINTENANCE)) ERR_MAINTENANCE_MODE)
    
    ;; Verify robot has required capabilities
    (asserts! (fold check-capability (get required-capabilities task-data) true) ERR_ROBOT_NOT_FOUND)
    
    ;; Update task assignment
    (map-set tasks
      { task-id: task-id }
      (merge task-data {
        assigned-robot: (some robot-id),
        status: "ASSIGNED",
        started-at: (some block-height)
      })
    )
    
    ;; Update robot status
    (map-set robots
      { robot-id: robot-id }
      (merge robot-data {
        status: STATUS_WORKING,
        current-task: (some task-id),
        last-updated: block-height
      })
    )
    
    (ok task-id)
  )
)

;; Helper function for capability checking
(define-private (check-capability (capability (string-ascii 20)) (has-all bool))
  (and has-all (has-capability (get capabilities (unwrap-panic (map-get? robots { robot-id: "temp" }))) capability))
)

;; Complete a task
(define-public (complete-task (task-id (string-ascii 30)) (robot-id (string-ascii 20)))
  (let (
    (task-data (unwrap! (map-get? tasks { task-id: task-id }) ERR_TASK_NOT_FOUND))
    (robot-data (unwrap! (map-get? robots { robot-id: robot-id }) ERR_ROBOT_NOT_FOUND))
  )
    ;; Verify authorization
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER)
                  (is-authorized-operator tx-sender)
                  (is-eq tx-sender (get owner robot-data))) ERR_UNAUTHORIZED)
    
    ;; Verify task is assigned to this robot
    (asserts! (is-eq (get assigned-robot task-data) (some robot-id)) ERR_UNAUTHORIZED)
    
    ;; Update task completion
    (map-set tasks
      { task-id: task-id }
      (merge task-data {
        status: "COMPLETED",
        completed-at: (some block-height)
      })
    )
    
    ;; Update robot status back to idle
    (map-set robots
      { robot-id: robot-id }
      (merge robot-data {
        status: STATUS_IDLE,
        current-task: none,
        last-updated: block-height
      })
    )
    
    ;; Update performance metrics
    (let (
      (metrics (unwrap-panic (map-get? performance-metrics { metric-id: robot-id })))
      (task-duration (- block-height (unwrap-panic (get started-at task-data))))
    )
      (map-set performance-metrics
        { metric-id: robot-id }
        (merge metrics {
          tasks-completed: (+ (get tasks-completed metrics) u1),
          total-runtime: (+ (get total-runtime metrics) task-duration),
          last-calculated: block-height
        })
      )
    )
    
    (ok task-id)
  )
)

;; Update robot position
(define-public (update-robot-position
  (robot-id (string-ascii 20))
  (new-x uint)
  (new-y uint)
  (new-z uint)
)
  (let (
    (robot-data (unwrap! (map-get? robots { robot-id: robot-id }) ERR_ROBOT_NOT_FOUND))
  )
    ;; Verify authorization
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER)
                  (is-authorized-operator tx-sender)
                  (is-eq tx-sender (get owner robot-data))) ERR_UNAUTHORIZED)
    
    ;; Validate coordinates
    (asserts! (valid-coordinates new-x new-y new-z) ERR_INVALID_COORDINATES)
    
    ;; Update robot position
    (map-set robots
      { robot-id: robot-id }
      (merge robot-data {
        position-x: new-x,
        position-y: new-y,
        position-z: new-z,
        last-updated: block-height
      })
    )
    
    (ok robot-id)
  )
)

;; Set robot maintenance mode
(define-public (set-maintenance-mode (robot-id (string-ascii 20)) (maintenance-on bool))
  (let (
    (robot-data (unwrap! (map-get? robots { robot-id: robot-id }) ERR_ROBOT_NOT_FOUND))
  )
    ;; Verify authorization
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER)
                  (is-eq tx-sender (get owner robot-data))) ERR_UNAUTHORIZED)
    
    ;; Update robot status
    (map-set robots
      { robot-id: robot-id }
      (merge robot-data {
        status: (if maintenance-on STATUS_MAINTENANCE STATUS_IDLE),
        last-updated: block-height
      })
    )
    
    (ok robot-id)
  )
)

;; Authorize operator
(define-public (authorize-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set authorized-operators operator true)
    (ok operator)
  )
)

;; ===========================
;; READ-ONLY FUNCTIONS
;; ===========================

;; Get robot information
(define-read-only (get-robot-info (robot-id (string-ascii 20)))
  (map-get? robots { robot-id: robot-id })
)

;; Get task information
(define-read-only (get-task-info (task-id (string-ascii 30)))
  (map-get? tasks { task-id: task-id })
)

;; Get performance metrics
(define-read-only (get-performance-metrics (metric-id (string-ascii 30)))
  (map-get? performance-metrics { metric-id: metric-id })
)

;; Find optimal robot for task
(define-read-only (find-optimal-robot
  (task-id (string-ascii 30))
  (candidate-robots (list 10 (string-ascii 20)))
)
  (let (
    (task-data (unwrap! (map-get? tasks { task-id: task-id }) ERR_TASK_NOT_FOUND))
  )
    ;; Return first available robot (simplified selection)
    (ok (unwrap! (element-at candidate-robots u0) ERR_ROBOT_NOT_FOUND))
  )
)

;; Check if operator is authorized
(define-read-only (is-operator-authorized (operator principal))
  (default-to false (map-get? authorized-operators operator))
)

;; Get robot distance from target
(define-read-only (get-robot-distance-to-target
  (robot-id (string-ascii 20))
  (target-x uint)
  (target-y uint)
  (target-z uint)
)
  (let (
    (robot-data (unwrap! (map-get? robots { robot-id: robot-id }) ERR_ROBOT_NOT_FOUND))
  )
    (ok (calculate-distance
      (get position-x robot-data)
      (get position-y robot-data)
      (get position-z robot-data)
      target-x
      target-y
      target-z
    ))
  )
)
