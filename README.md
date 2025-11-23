# VaxFlow

A verifiable supply chain protocol that tokenizes vaccine units and monitors cold chain data via decentralized oracles on the Stacks blockchain.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)
- [License](#license)

## Overview

VaxFlow is a Clarity smart contract that provides end-to-end traceability for vaccine supply chains. Each vaccine batch is represented as a unique NFT, enabling transparent tracking from manufacturer to patient. The protocol integrates decentralized oracles for real-time cold chain monitoring, automatically flagging batches that experience temperature excursions outside safe storage parameters.

## Features

### NFT-Based Batch Tokenization
- Each vaccine batch is minted as a unique non-fungible token (NFT)
- Complete metadata storage including manufacturer, vaccine type, quantity, and expiry dates
- Immutable provenance tracking from production to administration

### Cold Chain Monitoring
- Temperature recording via decentralized oracle network
- Automatic compliance verification against pharmaceutical-grade thresholds (-80C to 8C)
- Automatic batch compromise flagging when temperature excursions occur
- Complete temperature history with timestamps and location data

### Supply Chain Custody Tracking
- Full chain-of-custody records for each batch transfer
- Role-based access control (manufacturers, distributors, healthcare providers)
- Status lifecycle management (Created, In-Transit, Delivered, Administered, Compromised)

### Decentralized Oracle Network
- Registered oracle system for trusted temperature data submission
- Oracle management by contract owner
- Multi-oracle support for redundancy and validation

### Handler Authorization System
- Role-based handler registration (manufacturer, distributor, healthcare)
- Handler activation/deactivation controls
- Prevents unauthorized access to supply chain operations

## Technical Specifications

| Specification | Value |
|--------------|-------|
| Blockchain | Stacks |
| Language | Clarity 3 |
| Token Standard | Non-Fungible Token (NFT) |
| Temperature Range | -80C to 8C (-800 to 80 in tenths) |
| Batch ID | Auto-incrementing uint |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | err-owner-only | Caller is not contract owner |
| u101 | err-not-authorized | Caller lacks required authorization |
| u102 | err-batch-not-found | Specified batch ID does not exist |
| u103 | err-invalid-temperature | Temperature value is invalid |
| u104 | err-batch-already-exists | Batch ID already exists |
| u105 | err-batch-compromised | Batch has been compromised |
| u106 | err-invalid-status | Invalid status value provided |
| u107 | err-oracle-not-registered | Oracle is not registered |
| u108 | err-already-registered | Oracle is already registered |

### Batch Status Codes

| Code | Status | Description |
|------|--------|-------------|
| u1 | Created | Batch has been minted by manufacturer |
| u2 | In-Transit | Batch is being transported |
| u3 | Delivered | Batch has reached destination |
| u4 | Administered | Vaccines have been given to patients |
| u5 | Compromised | Batch failed temperature compliance |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli) - For deployment (optional)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/VaxFlow.git
cd VaxFlow
```

2. Install Clarinet (if not already installed):
```bash
# macOS
brew install clarinet

# Linux/Windows
# Download from https://github.com/hirosystems/clarinet/releases
```

3. Navigate to the contract directory:
```bash
cd VaxFlow_contract
```

4. Verify the installation:
```bash
clarinet check
```

5. Run tests:
```bash
clarinet test
```

## Usage Examples

### Starting a Console Session

```bash
cd VaxFlow_contract
clarinet console
```

### Register a Handler (Contract Owner Only)

```clarity
;; Register a manufacturer
(contract-call? .VaxFlow register-handler
    'ST1MANUFACTURER...
    "manufacturer"
    "PharmaCorp Inc")

;; Register a distributor
(contract-call? .VaxFlow register-handler
    'ST1DISTRIBUTOR...
    "distributor"
    "MedLogistics LLC")

;; Register a healthcare provider
(contract-call? .VaxFlow register-handler
    'ST1HEALTHCARE...
    "healthcare"
    "City Hospital")
```

### Register an Oracle (Contract Owner Only)

```clarity
;; Register a temperature monitoring oracle
(contract-call? .VaxFlow register-oracle 'ST1ORACLE...)
```

### Mint a Vaccine Batch (Manufacturer Only)

```clarity
;; Mint a new vaccine batch
;; Parameters: vaccine-type, quantity, production-date, expiry-date
(contract-call? .VaxFlow mint-vaccine-batch
    "COVID-19-mRNA"
    u1000
    u1704067200    ;; Production timestamp
    u1735689600)   ;; Expiry timestamp

;; Returns: (ok u1) - the new batch ID
```

### Transfer Batch to Another Handler

```clarity
;; Transfer batch to distributor
(contract-call? .VaxFlow transfer-batch
    u1                      ;; batch-id
    'ST1DISTRIBUTOR...      ;; recipient
    "Distribution Center A") ;; location
```

### Record Temperature Reading (Oracle Only)

```clarity
;; Record temperature (in tenths of degrees Celsius)
;; -200 = -20.0C, 40 = 4.0C
(contract-call? .VaxFlow record-temperature
    u1                          ;; batch-id
    -200                        ;; temperature: -20.0C
    "Cold Storage Facility B")  ;; location

;; Returns: (ok true) if temperature is valid
;; Returns: (ok false) if temperature caused compromise
```

### Update Batch Status

```clarity
;; Confirm delivery
(contract-call? .VaxFlow confirm-delivery u1)

;; Confirm administration
(contract-call? .VaxFlow confirm-administration u1)

;; Or use generic status update
(contract-call? .VaxFlow update-status u1 u3) ;; u3 = delivered
```

### Query Batch Information

```clarity
;; Get batch details
(contract-call? .VaxFlow get-batch-info u1)

;; Check if batch is compromised
(contract-call? .VaxFlow is-batch-compromised u1)

;; Get current holder
(contract-call? .VaxFlow get-batch-holder u1)

;; Get batch status
(contract-call? .VaxFlow get-batch-status u1)

;; Verify batch authenticity
(contract-call? .VaxFlow verify-batch u1)
```

### Query Temperature History

```clarity
;; Get temperature record count for batch
(contract-call? .VaxFlow get-temp-record-count u1)

;; Get specific temperature record
(contract-call? .VaxFlow get-temperature-record u1 u0) ;; batch 1, record 0
```

### Query Custody Chain

```clarity
;; Get transfer count for batch
(contract-call? .VaxFlow get-transfer-count u1)

;; Get specific custody record
(contract-call? .VaxFlow get-custody-record u1 u0) ;; batch 1, transfer 0
```

## Contract Functions

### Administrative Functions

| Function | Access | Description |
|----------|--------|-------------|
| `register-oracle` | Owner | Register a new oracle for temperature data submission |
| `remove-oracle` | Owner | Remove a registered oracle |
| `register-handler` | Owner | Register a supply chain handler with role and name |
| `deactivate-handler` | Owner | Deactivate a handler without removing their records |

### Batch Management Functions

| Function | Access | Description |
|----------|--------|-------------|
| `mint-vaccine-batch` | Manufacturer | Create a new vaccine batch as NFT |
| `transfer-batch` | Current Holder | Transfer batch custody to another authorized handler |
| `update-status` | Current Holder | Update batch status to a new value |
| `confirm-delivery` | Current Holder | Mark batch as delivered |
| `confirm-administration` | Current Holder | Mark vaccines as administered to patients |

### Oracle Functions

| Function | Access | Description |
|----------|--------|-------------|
| `record-temperature` | Oracle | Submit temperature reading for a batch |

### Read-Only Functions

| Function | Returns | Description |
|----------|---------|-------------|
| `get-batch-info` | Batch metadata | Complete batch information |
| `get-temperature-record` | Temperature record | Specific temperature reading |
| `get-temp-record-count` | uint | Number of temperature records for batch |
| `get-custody-record` | Custody record | Specific transfer record |
| `get-transfer-count` | uint | Number of transfers for batch |
| `is-oracle` | bool | Check if address is registered oracle |
| `get-handler-info` | Handler metadata | Handler registration details |
| `is-batch-compromised` | bool | Check if batch is compromised |
| `get-batch-holder` | principal | Current holder of batch |
| `get-batch-status` | uint | Current status code of batch |
| `get-total-batches` | uint | Total batches created |
| `get-oracle-count` | uint | Number of registered oracles |
| `verify-batch` | Verification result | Comprehensive batch authenticity check |

## Deployment Guide

### Local Development (Devnet)

1. Start a local Stacks devnet:
```bash
cd VaxFlow_contract
clarinet devnet start
```

2. Deploy the contract:
```bash
clarinet deployments apply -p deployments/default.devnet-plan.yaml
```

### Testnet Deployment

1. Configure your deployment settings in `Clarinet.toml` or create a deployment plan.

2. Generate a deployment plan:
```bash
clarinet deployments generate --testnet
```

3. Deploy to testnet:
```bash
clarinet deployments apply -p deployments/default.testnet-plan.yaml
```

4. Verify deployment on the [Stacks Explorer](https://explorer.stacks.co/?chain=testnet).

### Mainnet Deployment

1. Generate mainnet deployment plan:
```bash
clarinet deployments generate --mainnet
```

2. Review the deployment plan carefully.

3. Deploy to mainnet:
```bash
clarinet deployments apply -p deployments/default.mainnet-plan.yaml
```

### Post-Deployment Setup

After deploying, the contract owner must:

1. Register authorized oracles for temperature monitoring
2. Register supply chain handlers (manufacturers, distributors, healthcare providers)
3. Communicate contract address to all participants

## Security Notes

### Access Control

- **Contract Owner**: Only the deployer address can register/remove oracles and handlers
- **Manufacturers**: Only registered, active manufacturers can mint new batches
- **Current Holders**: Only the current batch holder can transfer or update status
- **Oracles**: Only registered oracles can submit temperature data

### Temperature Compliance

- Temperature readings outside the valid range (-80C to 8C) automatically mark batches as compromised
- Compromised batches cannot be transferred or have their status updated
- Compromise status is irreversible to ensure patient safety

### Best Practices

1. **Oracle Security**: Use multiple oracles from different providers to ensure data reliability and prevent single points of failure

2. **Handler Verification**: Thoroughly verify handler identities before registration to prevent unauthorized access

3. **Private Key Management**: Secure all private keys for registered handlers and oracles using hardware wallets or secure key management systems

4. **Monitoring**: Implement off-chain monitoring for temperature anomalies and immediate alerts

5. **Audit Trail**: All operations are recorded on-chain for complete auditability and regulatory compliance

6. **Expiry Dates**: Implement off-chain systems to check expiry dates before administration

### Limitations

- Temperature is stored in tenths of degrees Celsius (int type)
- Location data is limited to 100 ASCII characters
- Vaccine type is limited to 50 ASCII characters
- Handler names are limited to 100 ASCII characters
- Once a batch is compromised, it cannot be recovered

### Regulatory Compliance

This smart contract provides technical infrastructure for vaccine supply chain tracking. Organizations using VaxFlow must ensure compliance with:

- FDA regulations (21 CFR Part 11)
- EU GDP (Good Distribution Practice) guidelines
- WHO vaccine storage and handling guidelines
- Local pharmaceutical distribution regulations

## License

[Specify your license here]

---

For questions, issues, or contributions, please open an issue on the project repository.
