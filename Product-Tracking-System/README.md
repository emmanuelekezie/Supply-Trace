# Supply Chain Material Tracking Protocol

## Overview

A blockchain-based smart contract system for end-to-end tracking of raw materials throughout the entire supply chain lifecycle. This contract ensures authenticity verification, quality compliance monitoring, and transparent custody transfers between authorized supply chain participants from sourcing to final delivery.

## Features

- Complete material lifecycle tracking from sourcing to delivery
- Authorized participant management with role-based access control
- Comprehensive audit trail for all material events
- Quality certification and compliance management
- Real-time environmental condition monitoring (temperature and humidity)
- Custody transfer with full provenance tracking
- Quantity modification tracking for processing and replenishment
- Material authenticity verification

## Lifecycle Stages

Materials progress through the following stages:

1. **Sourced** (stage 1) - Initial material sourcing
2. **In Transit** (stage 2) - Material in transportation
3. **Processed** (stage 3) - Material undergoing processing
4. **Manufactured** (stage 4) - Material transformed into products
5. **Distributed** (stage 5) - Products distributed to network
6. **Delivered** (stage 6) - Final delivery completed

## Core Functions

### Participant Management

#### add-participant
Registers a new authorized participant in the supply chain network.

**Parameters:**
- `participant` (principal) - Address of the participant
- `company-name` (string-ascii 64) - Company name
- `role` (string-ascii 32) - Role in supply chain
- `facility-location` (string-ascii 128) - Physical facility location
- `certifications` (list of string-ascii 64) - Up to 5 certifications

**Authorization:** Contract owner only

**Example:**
```clarity
(contract-call? .supply-chain add-participant 
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
  "Acme Manufacturing"
  "Manufacturer"
  "123 Industrial Way, Detroit, MI"
  (list "ISO9001" "ISO14001"))
```

#### deactivate-participant
Deactivates an existing participant's authorization.

**Parameters:**
- `participant` (principal) - Address of participant to deactivate

**Authorization:** Contract owner only

### Material Registration and Tracking

#### register-material
Registers a new material with complete initial tracking information.

**Parameters:**
- `material-id` (string-ascii 64) - Unique material identifier
- `origin-location` (string-ascii 128) - Source location
- `quantity` (uint) - Initial quantity
- `unit-of-measure` (string-ascii 32) - Unit type (kg, lbs, units, etc.)
- `certifications` (list of string-ascii 64) - Up to 10 certifications
- `current-location` (string-ascii 128) - Current physical location
- `batch-id` (string-ascii 32) - Batch identifier
- `temperature` (optional int) - Current temperature in Celsius
- `humidity` (optional uint) - Current humidity percentage
- `expiry-block` (optional uint) - Expiration block height

**Authorization:** Authorized participants only

**Example:**
```clarity
(contract-call? .supply-chain register-material
  "MAT-2024-001"
  "Supplier Warehouse A, Shanghai"
  u1000
  "kg"
  (list "OrganicCert" "FairTrade")
  "Warehouse A, Shanghai"
  "BATCH-2024-Q1-001"
  (some 15)
  (some u60)
  (some u150000))
```

#### update-material-stage
Updates the lifecycle stage and environmental conditions of a material.

**Parameters:**
- `material-id` (string-ascii 64) - Material identifier
- `new-stage` (uint) - New lifecycle stage (1-6)
- `new-location` (string-ascii 128) - Updated location
- `details` (string-ascii 256) - Event description
- `temperature` (optional int) - Current temperature
- `humidity` (optional uint) - Current humidity

**Authorization:** Authorized participants only

**Validation:** Stage transitions must be sequential and valid

#### transfer-custody
Transfers material custody to another authorized participant.

**Parameters:**
- `material-id` (string-ascii 64) - Material identifier
- `new-holder` (principal) - New custody holder address
- `transfer-location` (string-ascii 128) - Transfer location
- `details` (string-ascii 256) - Transfer details

**Authorization:** Current material holder only

**Validation:** Both parties must be authorized participants

#### modify-quantity
Modifies material quantity for processing, consumption, or replenishment.

**Parameters:**
- `material-id` (string-ascii 64) - Material identifier
- `quantity-delta` (int) - Quantity change (positive or negative)
- `reason` (string-ascii 128) - Reason for modification
- `location` (string-ascii 128) - Location of modification

**Authorization:** Material holder or authorized participants

**Validation:** Final quantity cannot be negative

### Quality and Certification Management

#### create-quality-standard
Creates a new quality standard definition.

**Parameters:**
- `standard-id` (string-ascii 32) - Standard identifier
- `name` (string-ascii 64) - Standard name
- `description` (string-ascii 256) - Detailed description
- `requirements` (list of string-ascii 128) - Up to 10 requirements

**Authorization:** Authorized participants only

#### add-certification
Adds a quality certification to a material.

**Parameters:**
- `material-id` (string-ascii 64) - Material identifier
- `standard-id` (string-ascii 32) - Quality standard identifier
- `document-hash` (string-ascii 64) - Certification document hash
- `expiry-block` (optional uint) - Certification expiry block

**Authorization:** Authorized participants only

## Read-Only Functions

### get-material
Retrieves complete material information.

**Parameters:**
- `material-id` (string-ascii 64)

**Returns:** Material record or none

### get-audit-event
Retrieves a specific audit trail event.

**Parameters:**
- `material-id` (string-ascii 64)
- `event-index` (uint)

**Returns:** Event record or none

### get-event-count
Returns the total number of audit events for a material.

**Parameters:**
- `material-id` (string-ascii 64)

**Returns:** Event count (uint)

### get-participant
Retrieves participant information.

**Parameters:**
- `participant` (principal)

**Returns:** Participant record or none

### check-authorization
Checks if a participant is authorized and active.

**Parameters:**
- `participant` (principal)

**Returns:** Boolean

### get-quality-standard
Retrieves quality standard details.

**Parameters:**
- `standard-id` (string-ascii 32)

**Returns:** Standard record or none

### get-certification
Retrieves certification details for a material.

**Parameters:**
- `material-id` (string-ascii 64)
- `standard-id` (string-ascii 32)

**Returns:** Certification record or none

### verify-material-authenticity
Verifies material authenticity and returns key provenance data.

**Parameters:**
- `material-id` (string-ascii 64)

**Returns:** Provenance summary or none

## Error Codes

- `u100` - ERR-UNAUTHORIZED-ACCESS: Caller lacks required authorization
- `u101` - ERR-MATERIAL-NOT-FOUND: Material does not exist
- `u102` - ERR-INVALID-STAGE-TRANSITION: Invalid lifecycle stage change
- `u103` - ERR-INVALID-PARTICIPANT: Invalid participant address or data
- `u104` - ERR-DUPLICATE-ENTRY: Record already exists
- `u105` - ERR-INVALID-LOCATION: Invalid location format
- `u106` - ERR-INVALID-TIMESTAMP: Invalid timestamp value
- `u107` - ERR-INVALID-QUANTITY: Invalid quantity value
- `u108` - ERR-PARTICIPANT-NOT-FOUND: Participant does not exist
- `u109` - ERR-INVALID-CERTIFICATION: Invalid certification data
- `u110` - ERR-MATERIAL-ALREADY-PROCESSED: Material already processed
- `u111` - ERR-INVALID-INPUT: General input validation failure

## Configuration Constants

- Maximum string length: 256 characters
- Minimum material quantity: 1 unit
- Temperature range: -1000°C to 1000°C
- Humidity range: 0% to 100%
- Maximum certifications per participant: 5
- Maximum certifications per material: 10
- Maximum requirements per standard: 10

## Data Structures

### Material Registry
Stores complete material information including origin, current state, environmental conditions, and certifications.

### Audit Trail
Immutable log of all material events with timestamps, actors, locations, and detailed descriptions.

### Participant Registry
Registry of authorized supply chain participants with roles, certifications, and active status.

### Quality Standards
Definitions of quality standards with requirements and specifications.

### Material Certifications
Links materials to quality standards with issuance and expiry information.

## Security Features

- Role-based access control
- Contract owner privileges for participant management
- Custody verification for transfers
- Input validation on all functions
- Sequential stage progression enforcement
- Active status checks for all participants

## Use Cases

- Agricultural product tracking from farm to table
- Pharmaceutical supply chain management
- Electronics component traceability
- Food safety and quality assurance
- Ethical sourcing verification
- Regulatory compliance documentation
- Cold chain monitoring
- Recall management