# Cross-Border Remittance Hub

A blockchain-based remittance platform enabling low-fee international money transfers with real-time foreign exchange (FX) quotes and instant local payouts.

## Overview

The Cross-Border Remittance Hub revolutionizes international money transfers by leveraging blockchain technology to provide transparent, low-cost, and near-instant cross-border payments. The system ingests real-time FX rates from trusted oracles, locks funds securely in escrow, and enables recipients to claim their funds instantly in their local currency.

## Key Features

### Real-Time FX Rate Integration
- **Oracle-Driven Quotes**: Fetch live foreign exchange rates from trusted data sources
- **Slippage Protection**: Configurable slippage tolerance to protect against rate volatility
- **Quote Expiry**: Time-bound quotes to ensure rate accuracy and prevent stale data usage
- **Multi-Currency Support**: Handle multiple currency pairs for global coverage

### Secure Escrow System
- **Trustless Fund Locking**: Sender funds are locked in smart contract escrow
- **Cross-Chain Proof Verification**: Cryptographic proof of receipt validation
- **Atomic Settlement**: All-or-nothing transaction guarantees
- **Automated Release**: Funds automatically released upon valid proof submission

### Instant Local Payouts
- **Zero Confirmation Delay**: Recipients receive funds immediately upon verification
- **Local Currency Conversion**: Automatic conversion to recipient's preferred currency
- **Minimal Fees**: Reduced costs compared to traditional remittance services
- **Transparent Tracking**: Complete transaction visibility from send to receive

## Smart Contracts

### oracle-adapter
Manages FX rate ingestion and validation with slippage and expiry controls.

**Core Functionality:**
- Ingest and store FX quotes from authorized oracles
- Validate quote freshness based on timestamp and expiry settings
- Enforce slippage limits to protect users from unfavorable rate changes
- Query current rates for supported currency pairs
- Manage authorized oracle addresses

### escrow-bridge
Handles fund locking, cross-chain proof verification, and recipient payouts.

**Core Functionality:**
- Lock sender funds in escrow with transaction metadata
- Validate cross-chain receipt proofs
- Release funds to recipients upon successful verification
- Track escrow status and transaction history
- Handle refunds for failed or expired transactions

## Use Cases

### For Senders
- Send money internationally with transparent, low fees
- Lock in favorable exchange rates instantly
- Track transfer status in real-time
- Receive confirmation of successful delivery

### For Recipients
- Receive funds in local currency without delays
- No need for traditional banking intermediaries
- Instant access to transferred funds
- Secure and verifiable transactions

### For Service Providers
- Offer competitive remittance services with reduced overhead
- Leverage blockchain transparency for compliance
- Integrate with existing financial infrastructure
- Scale globally without traditional banking constraints

## Technical Architecture

The system is built on Clarity smart contracts deployed on the Stacks blockchain, providing:

- **Immutability**: Transaction records cannot be altered or deleted
- **Transparency**: All operations are publicly auditable on-chain
- **Security**: Cryptographic guarantees protect funds and data integrity
- **Decentralization**: No single point of failure or centralized control
- **Interoperability**: Support for cross-chain transactions and proofs

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for contract interaction
- Basic understanding of Clarity smart contracts
- Node.js and npm for testing

### Installation

```bash
# Clone the repository
git clone https://github.com/ucheg0283-lang/Cross-Border-Remittance-Hub.git

# Navigate to project directory
cd Cross-Border-Remittance-Hub

# Install dependencies
npm install

# Run tests
clarinet test

# Check contract syntax
clarinet check
```

### Deployment

```bash
# Deploy to testnet
clarinet deploy --testnet

# Deploy to mainnet
clarinet deploy --mainnet
```

## Contract Interaction Examples

### Submit FX Quote (Oracle)

```clarity
;; Oracle submits USD to EUR rate
(contract-call? .oracle-adapter submit-fx-quote
  "USD"
  "EUR"
  u850000  ;; 0.85 EUR per USD (6 decimals)
  u3600)   ;; Valid for 1 hour
```

### Lock Funds for Remittance

```clarity
;; Sender locks 1000 USD for remittance
(contract-call? .escrow-bridge lock-funds
  u1000000000  ;; 1000 USD (6 decimals)
  "USD"
  "EUR"
  'SP2RECIPIENT-ADDRESS
  "transaction-ref-123")
```

### Claim Funds with Proof

```clarity
;; Recipient claims funds with cross-chain proof
(contract-call? .escrow-bridge release-funds
  "transaction-ref-123"
  0x1234567890abcdef  ;; Cross-chain proof
  'SP2RECIPIENT-ADDRESS)
```

## Currency Codes

The system supports major currency codes including:
- **USD** - United States Dollar
- **EUR** - Euro
- **GBP** - British Pound Sterling
- **JPY** - Japanese Yen
- **CNY** - Chinese Yuan
- **INR** - Indian Rupee
- **MXN** - Mexican Peso
- **PHP** - Philippine Peso
- And more...

## Security Considerations

- **Oracle Authorization**: Only whitelisted oracles can submit FX quotes
- **Rate Validation**: All quotes undergo slippage and expiry checks
- **Proof Verification**: Cross-chain proofs are cryptographically validated
- **Access Controls**: Strict permissions for sensitive operations
- **Escrow Safety**: Funds remain locked until valid proof is provided
- **Refund Mechanisms**: Senders can reclaim funds after expiry period

## Fee Structure

- **Base Fee**: Minimal flat fee per transaction
- **FX Spread**: Small percentage on currency conversion (typically <1%)
- **No Hidden Charges**: All fees disclosed upfront
- **Gas Optimization**: Efficient contracts minimize blockchain fees

## Roadmap

- [x] Core oracle and escrow contracts
- [ ] Multi-oracle aggregation for rate consensus
- [ ] Support for additional blockchain networks
- [ ] Mobile app for end-users
- [ ] Integration with local payment networks
- [ ] Automated market maker (AMM) for liquidity
- [ ] Regulatory compliance features
- [ ] Advanced analytics dashboard

## Compliance & Regulations

The system is designed with regulatory compliance in mind:
- Transaction monitoring capabilities
- KYC/AML integration points
- Audit trail preservation
- Reporting tools for regulatory authorities
- Configurable limits and controls

## Contributing

Contributions are welcome! Please feel free to submit pull requests or open issues for bugs, feature requests, or improvements.

### Development Guidelines
- Write clear, well-documented code
- Include unit tests for new features
- Follow Clarity best practices
- Update documentation as needed

## License

MIT License - see LICENSE file for details

## Support

For questions, issues, or support:
- Open a GitHub issue
- Contact the development team
- Join our community channels

## Acknowledgments

Built with Clarity on the Stacks blockchain, enabling Bitcoin-secured smart contracts for global financial inclusion.

---

**Empowering Global Remittances Through Blockchain Technology**
