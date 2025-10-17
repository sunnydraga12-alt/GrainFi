
## Overview

GrainFi is a decentralized system for tokenizing grain warehouse receipts, enabling farmers, traders, and investors to trade grain commodities through blockchain-based warehouse receipts. The system digitizes traditional warehouse receipts, making grain trading more efficient, transparent, and accessible.

## System Architecture

The GrainFi system consists of two main smart contracts:

### 1. Warehouse Registry Contract (`warehouse-registry.clar`)
- **Purpose**: Core contract managing grain warehouses, deposits, and receipt issuance
- **Key Features**:
  - Warehouse registration and management
  - Grain deposit tracking and validation
  - Warehouse receipt generation and management
  - Quality grade verification system
  - Withdrawal and redemption processes

### 2. Grain Token Contract (`grain-token.clar`)
- **Purpose**: SIP-010 compatible fungible token representing grain warehouse receipts
- **Key Features**:
  - Tokenized grain warehouse receipts
  - Transfer and trading functionality
  - Metadata tracking for grain type and quality
  - Integration with warehouse registry for redemption

## Core Concepts

### Warehouse Receipts
Digital representations of physical grain stored in registered warehouses. Each receipt contains:
- Grain type (wheat, corn, soybeans, etc.)
- Quantity (in bushels)
- Quality grade
- Storage location (warehouse ID)
- Issue date and expiration
- Current owner

### Grain Types Supported
- **Wheat**: Hard red winter, soft red winter, hard red spring
- **Corn**: Yellow corn, white corn  
- **Soybeans**: #1 Yellow soybeans
- **Rice**: Long grain, medium grain
- **Oats**: #1 White oats

### Quality Grades
Following USDA grain grading standards:
- Grade 1: Premium quality
- Grade 2: Good quality  
- Grade 3: Fair quality
- Grade 4: Poor quality

## Smart Contract Features

### Warehouse Management
- Register new grain warehouses
- Set storage capacity and supported grain types
- Manage warehouse operator permissions
- Track warehouse utilization and inventory

### Grain Deposits
- Deposit grain into registered warehouses
- Generate warehouse receipts as proof of storage
- Validate grain quality and quantity
- Issue corresponding grain tokens

### Token Trading
- Transfer grain tokens between parties
- Trade warehouse receipts on secondary markets
- Maintain grain metadata throughout transfers
- Track ownership history

### Grain Redemption
- Redeem grain tokens for physical grain
- Validate warehouse receipt authenticity
- Process physical grain withdrawal
- Update inventory and burn redeemed tokens

## Getting Started

### Prerequisites
- [Clarinet CLI](https://docs.hiro.so/clarinet) installed
- Node.js and npm for testing

### Installation
```bash
git clone <repository-url>
cd GrainFi
npm install
```

### Testing
```bash
# Check contract syntax
clarinet check

# Run contract tests
npm test
```

### Deployment
```bash
# Deploy to testnet
clarinet publish --testnet

# Deploy to mainnet
clarinet publish --mainnet
```

## Usage Examples

### Register a Warehouse
```clarity
;; Register a new grain warehouse
(contract-call? .warehouse-registry register-warehouse 
  "Midwest Grain Storage" 
  1000000 ;; 1M bushel capacity
  (list "wheat" "corn" "soybeans"))
```

### Deposit Grain
```clarity
;; Deposit 5000 bushels of Grade 1 wheat
(contract-call? .warehouse-registry deposit-grain
  u1 ;; warehouse-id
  "wheat"
  u5000 ;; quantity in bushels  
  u1) ;; grade
```

### Transfer Grain Tokens
```clarity
;; Transfer 1000 grain tokens to another user
(contract-call? .grain-token transfer
  u1000 ;; amount
  tx-sender
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7) ;; recipient
```

### Redeem Physical Grain
```clarity
;; Redeem 2000 bushels from warehouse
(contract-call? .warehouse-registry redeem-grain
  u1 ;; receipt-id
  u2000) ;; quantity to redeem
```

## Security Considerations

- **Access Control**: Only registered warehouse operators can manage deposits
- **Quality Validation**: All grain deposits require quality verification
- **Receipt Integrity**: Warehouse receipts are cryptographically secured
- **Redemption Limits**: Users can only redeem grain they own
- **Capacity Checks**: Warehouses cannot exceed storage capacity

## Economic Model

### Fee Structure
- Warehouse registration: 1000 STX
- Grain deposit: 0.1% of grain value
- Token transfers: 0.05% of transfer amount
- Grain redemption: 0.2% of redeemed value

### Incentives
- Warehouse operators earn storage fees
- Token holders can earn yield through lending
- Early adopters receive platform governance tokens

## Roadmap

### Phase 1 (Current)
- ✅ Core warehouse registry functionality
- ✅ Basic grain tokenization
- ✅ Simple transfer mechanics

### Phase 2 (Q2 2024)
- 🔄 Advanced quality verification
- 🔄 Multi-warehouse receipts
- 🔄 Price oracle integration

### Phase 3 (Q3 2024)
- ⏳ Cross-chain compatibility
- ⏳ DeFi protocol integrations
- ⏳ Mobile application

## Contributing

1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

## License

MIT License - see LICENSE file for details

## Contact

- Website: https://grainfi.io
- Discord: https://discord.gg/grainfi
- Twitter: @GrainFiProtocol
- Email: team@grainfi.io

---

**Disclaimer**: This is experimental software. Use at your own risk. Always verify grain quality and warehouse credentials before trading.