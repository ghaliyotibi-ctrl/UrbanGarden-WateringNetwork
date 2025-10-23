# UrbanGarden-WateringNetwork

Community garden irrigation management with water usage tracking, scheduling coordination, and harvest monitoring.

## Overview

UrbanGarden-WateringNetwork is a blockchain-based smart contract system designed to help urban community gardens manage their irrigation systems, track water usage, coordinate schedules, and monitor harvests. The system provides transparency, fairness, and efficiency in shared garden resource management.

## Features

### 1. Plot Sensor Registry
- Map garden plots with comprehensive environmental data
- Track soil moisture levels for optimal irrigation
- Monitor sunlight exposure for plant health
- Record plant types and their specific water requirements
- Identify water access points for efficient distribution

### 2. Irrigation Schedule Optimizer
- Integrate weather forecast data for smart watering decisions
- Automate watering alerts based on soil conditions and forecasts
- Coordinate shared hose access times to prevent conflicts
- Log water consumption for sustainability tracking
- Optimize irrigation schedules to conserve water resources

### 3. Harvest Yield Tracker
- Record crop production quantities and quality
- Analyze seasonal trends and patterns
- Calculate success rates for different plant varieties
- Track community food bank donations
- Generate insights for future planting decisions

### 4. Gardener Contribution Rewards
- Token-based incentive system for active participation
- Reward plot maintenance and care activities
- Recognize watering volunteers who help others
- Incentivize compost donors for sustainable practices
- Encourage knowledge sharing and community engagement

## Smart Contracts

The system consists of four interconnected smart contracts:

1. **plot-sensor-registry.clar** - Garden plot and sensor data management
2. **irrigation-schedule-optimizer.clar** - Water scheduling and optimization
3. **harvest-yield-tracker.clar** - Crop production monitoring
4. **gardener-contribution-rewards.clar** - Community incentive system

## Technology Stack

- **Blockchain**: Stacks blockchain
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Clarinet test suite

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Git for version control
- Node.js (for package management)

### Installation

```bash
# Clone the repository
git clone https://github.com/ghaliyotibi-ctrl/UrbanGarden-WateringNetwork.git

# Navigate to project directory
cd UrbanGarden-WateringNetwork

# Check contract syntax
clarinet check

# Run tests
clarinet test
```

## Usage

### Registering a Garden Plot

```clarity
(contract-call? .plot-sensor-registry register-plot 
  plot-id 
  soil-moisture 
  sunlight-exposure 
  plant-type 
  water-access-point)
```

### Scheduling Irrigation

```clarity
(contract-call? .irrigation-schedule-optimizer schedule-watering
  plot-id
  start-time
  duration
  water-amount)
```

### Recording Harvest

```clarity
(contract-call? .harvest-yield-tracker record-harvest
  plot-id
  crop-type
  quantity
  quality-rating)
```

### Claiming Rewards

```clarity
(contract-call? .gardener-contribution-rewards claim-reward
  contribution-type
  contribution-data)
```

## Architecture

The system is designed with modularity and simplicity in mind:

- Each contract operates independently without cross-contract calls
- Data is stored efficiently using Clarity's native data structures
- Access control ensures only authorized users can modify data
- Events are emitted for off-chain monitoring and analytics

## Contributing

We welcome contributions from the community! Please follow these steps:

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## Security

- All contracts implement proper authorization checks
- Data validation ensures integrity of stored information
- No external dependencies or cross-contract vulnerabilities
- Regular security audits recommended before production deployment

## License

This project is open source and available for community use.

## Support

For questions, issues, or suggestions:
- Open an issue on GitHub
- Contact the development team
- Join our community discussions

## Roadmap

- [ ] Mobile app integration for real-time notifications
- [ ] Weather API integration for automatic forecasting
- [ ] IoT sensor integration for automated data collection
- [ ] Multi-garden network support
- [ ] Advanced analytics dashboard
- [ ] Seasonal planning recommendations

## Acknowledgments

Built for urban communities passionate about sustainable agriculture and collaborative resource management.

---

**Note**: This is a smart contract system designed for transparency and community coordination. Always verify on-chain data and ensure proper access controls in production environments.
