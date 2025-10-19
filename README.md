# E-Commerce Shipping Insurance System

## Overview

The E-Commerce Shipping Insurance System is a parametric insurance solution built on the Stacks blockchain, designed to protect online retailers and customers from delivery delays and package damage. This system provides automated, transparent, and efficient insurance coverage for e-commerce shipments.

## Features

### Core Functionality
- **Parametric Insurance Coverage**: Automated payouts based on predefined shipping parameters
- **Real-time Tracking Integration**: Connect with shipping carrier APIs and IoT sensors
- **Automated Claims Processing**: Smart contract-driven claim verification and settlement
- **Multi-carrier Support**: Compatible with major shipping providers
- **Damage Detection**: Integration with package sensors for damage monitoring

### Key Benefits
- **Reduced Processing Time**: Automated claim processing eliminates manual review delays
- **Transparency**: All transactions and claim settlements recorded on blockchain
- **Cost Efficiency**: Lower operational costs compared to traditional insurance models
- **Customer Trust**: Guaranteed payouts based on objective shipping data
- **Scalability**: Handle high volumes of shipments and claims

## Architecture

### Smart Contracts

#### 1. Logistics Tracking Oracle (`logistics-tracking-oracle`)
- **Purpose**: Shipping carrier APIs and package sensor data integration for delivery monitoring
- **Key Functions**:
  - Register shipping providers and their API endpoints
  - Process real-time tracking updates
  - Validate delivery status and timestamps
  - Store package sensor readings (temperature, shock, humidity)
  - Emit events for status changes

#### 2. Shipping Disruption Claims (`shipping-disruption-claims`)
- **Purpose**: Automated refunds for customers when packages are delayed or damaged during transit
- **Key Functions**:
  - Create insurance policies for shipments
  - Process claims based on oracle data
  - Calculate and distribute payouts
  - Manage policy premiums and coverage limits
  - Handle dispute resolution

## Technical Specifications

### Blockchain Platform
- **Network**: Stacks Blockchain
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet

### Insurance Parameters
- **Delay Threshold**: Configurable delay period (default: 3 business days)
- **Damage Detection**: Sensor-based damage indicators
- **Coverage Limits**: Customizable per shipment value
- **Premium Calculation**: Risk-based pricing model

### Integration Points
- **Shipping APIs**: FedEx, UPS, USPS, DHL tracking APIs
- **IoT Sensors**: Temperature, shock, humidity, GPS tracking
- **E-commerce Platforms**: Shopify, WooCommerce, Magento integration
- **Payment Systems**: Cryptocurrency and fiat payment support

## Getting Started

### Prerequisites
- Node.js (v16 or higher)
- Clarinet CLI
- Git

### Installation

1. Clone the repository:
   ```bash
   git clone https://github.com/bidamohammed1030-spec/E-Commerce-Shipping-Insurance-System.git
   cd E-Commerce-Shipping-Insurance-System
   ```

2. Install dependencies:
   ```bash
   npm install
   ```

3. Check contract syntax:
   ```bash
   clarinet check
   ```

### Development

1. Create new contracts:
   ```bash
   clarinet contract new contract-name
   ```

2. Run tests:
   ```bash
   npm test
   ```

3. Deploy to testnet:
   ```bash
   clarinet deploy --testnet
   ```

## Usage Examples

### Creating a Shipping Policy
```clarity
(contract-call? .shipping-disruption-claims create-policy 
    u1000000 ;; coverage amount in microSTX
    "TRACK123" ;; tracking number
    u1728000000 ;; expected delivery timestamp
    tx-sender ;; policy holder
)
```

### Submitting Tracking Data
```clarity
(contract-call? .logistics-tracking-oracle update-tracking-status 
    "TRACK123" ;; tracking number
    "DELAYED" ;; status
    u1728086400 ;; timestamp
)
```

### Filing a Claim
```clarity
(contract-call? .shipping-disruption-claims file-claim 
    "TRACK123" ;; tracking number
    "DELAY" ;; claim type
)
```

## Testing

The project includes comprehensive tests for all contract functions:

- **Unit Tests**: Individual function testing
- **Integration Tests**: Cross-contract interaction testing
- **Scenario Tests**: Real-world use case simulations

Run tests with:
```bash
npm test
```

## Security Considerations

- **Oracle Security**: Multi-source data validation prevents manipulation
- **Access Controls**: Role-based permissions for administrative functions
- **Rate Limiting**: Prevents spam and abuse of contract functions
- **Audit Trail**: All transactions logged for transparency and compliance

## Roadmap

### Phase 1 (Current)
- ✅ Core contract development
- ✅ Basic tracking integration
- ✅ Automated claim processing

### Phase 2 (Q1 2024)
- [ ] Advanced IoT sensor integration
- [ ] Multi-currency support
- [ ] Mobile application
- [ ] Enhanced analytics dashboard

### Phase 3 (Q2 2024)
- [ ] Machine learning risk assessment
- [ ] Cross-border shipping support
- [ ] Enterprise API platform
- [ ] White-label solutions

## Contributing

We welcome contributions from the community. Please follow these steps:

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests for new functionality
5. Submit a pull request

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## Support

For support and questions:
- **Issues**: [GitHub Issues](https://github.com/bidamohammed1030-spec/E-Commerce-Shipping-Insurance-System/issues)
- **Documentation**: [Stacks Documentation](https://docs.stacks.co/)
- **Community**: [Discord](https://discord.gg/stacks)

## Acknowledgments

- Stacks Foundation for blockchain infrastructure
- Clarinet team for development tools
- E-commerce community for feedback and requirements
- Open source contributors

---

*Built with ❤️ on the Stacks blockchain*