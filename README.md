# Building Envelope Retrofit Bond

## Overview

The Building Envelope Retrofit Bond is an innovative outcome-based financing system tied to reduced heating and cooling loads. This smart contract platform enables transparent, verifiable, and automated financing for building envelope improvements by measuring actual energy savings performance.

## System Description

This platform provides a decentralized solution for financing building envelope retrofits through performance-based bonds. The system measures real energy savings by analyzing heating and cooling degree days (HDD/CDD), normalizing for weather conditions, and calculating payments based on actual measured savings in MMBtu avoided.

### Key Features

- **Weather Normalization**: HDD/CDD regression analysis with occupancy and internal gains adjustments
- **Thermal Performance Modeling**: Calibrate building UA values from interval energy data and blower door test results
- **Performance-Based Payments**: Dollar-per-MMBtu avoided with comfort and moisture constraints

## Contracts

### weather-normalization

Handles heating and cooling degree day regression analysis with adjustments for:
- Occupancy patterns
- Internal heat gains
- Weather normalization factors
- Baseline energy consumption calculations

### thermal-leakage-model

Calibrates thermal performance metrics including:
- UA (overall heat transfer coefficient) calculation
- Integration with interval energy data
- Blower door test result validation
- Thermal leakage quantification

### pay-for-savings

Manages the financial settlement mechanism:
- MMBtu savings calculation
- Payment distribution based on avoided energy
- Comfort constraint validation
- Moisture level monitoring and enforcement

## How It Works

1. **Baseline Establishment**: Initial energy consumption is measured and weather-normalized
2. **Retrofit Implementation**: Building envelope improvements are completed
3. **Performance Monitoring**: Continuous measurement of energy consumption with weather normalization
4. **Savings Calculation**: Actual savings are calculated using thermal models and adjusted for occupancy
5. **Payment Settlement**: Automatic payment distribution based on verified savings

## Use Cases

- Commercial building energy efficiency financing
- Residential retrofit project funding
- Energy service company (ESCO) performance contracts
- Green building investment verification
- Carbon offset credit generation

## Technical Stack

- **Blockchain**: Stacks
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet

## Getting Started

### Prerequisites

- Clarinet installed
- Node.js and npm
- Stacks wallet

### Installation

```bash
# Clone the repository
git clone <repository-url>

# Navigate to project directory
cd Building-Envelope-Retrofit-Bond

# Install dependencies
npm install

# Run tests
npm test

# Check contracts
clarinet check
```

## Development

### Running Tests

```bash
clarinet test
```

### Checking Contract Syntax

```bash
clarinet check
```

### Deploying Contracts

Follow the Clarinet deployment guide for deploying to testnet or mainnet.

## Architecture

The system consists of three interconnected smart contracts that work together to provide a complete retrofit financing solution:

- Weather normalization provides baseline and post-retrofit consumption data
- Thermal leakage modeling validates the physical improvements
- Pay-for-savings handles the financial transactions based on verified results

## Benefits

### For Building Owners
- No upfront capital required
- Payment only for verified savings
- Improved building comfort and performance

### For Investors
- Transparent, blockchain-verified performance metrics
- Automated settlement based on real data
- Reduced counterparty risk

### For Contractors
- Performance-based revenue opportunities
- Reduced payment disputes
- Verifiable track record of savings

## Security Considerations

- All measurements are cryptographically verified
- Multi-party validation of savings calculations
- Immutable record of performance data
- Transparent payment distribution logic

## License

MIT License

## Contributing

Contributions are welcome! Please submit pull requests or open issues for discussion.

## Contact

For questions or support, please open an issue in the repository.

## Acknowledgments

This project leverages the Stacks blockchain and Clarity smart contract language to bring transparency and automation to energy efficiency financing.
