# 📜 Will & Testament Smart Contract

A Clarity smart contract that automatically distributes assets to beneficiaries when specific conditions are met, including death certificate verification from an oracle or time-based inactivity triggers.

## 🌟 Features

- **Automated Asset Distribution** 💰 - Automatically transfers STX tokens to beneficiaries
- **Death Certificate Oracle** 🏥 - Integrates with external oracles for death verification
- **Inactivity Triggers** ⏰ - Executes will after extended periods of inactivity
- **Emergency Execution** 🚨 - Allows emergency contacts to execute the will
- **Beneficiary Management** 👥 - Add and manage multiple beneficiaries with percentages
- **Secure Withdrawals** 🔒 - Testator can withdraw funds before execution

## 🚀 Quick Start

### Prerequisites
- [Clarinet](https://docs.hiro.so/clarinet) installed
- Stacks wallet for testing

### Installation

```bash
git clone <repository-url>
cd Will---Testament-Smart-Contract
clarinet console
```

## 📖 Usage Guide

### 1. Create a Will 📝
```clarity
(contract-call? .Will-and-Testament create-will (some 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7))
```

### 2. Deposit Funds 💵
```clarity
(contract-call? .Will-and-Testament deposit-funds u1000000)
```

### 3. Add Beneficiaries 👨‍👩‍👧‍👦
```clarity
(contract-call? .Will-and-Testament add-beneficiary 'SP2HC83DKG3X7R3V2Q9JKFX71ZDFJHW2VFJ0SPG0W u50)
```

### 4. Set Oracle (Contract Owner Only) 🔮
```clarity
(contract-call? .Will-and-Testament set-oracle 'SP1ORACLE-ADDRESS)
```

### 5. Execute Will ⚖️
```clarity
(contract-call? .Will-and-Testament execute-will 'SP-TESTATOR-ADDRESS)
```

## 🛠️ Contract Functions

### Public Functions

| Function | Description | Parameters |
|----------|-------------|------------|
| `create-will` | Create a new will | `emergency-contact` (optional principal) |
| `add-beneficiary` | Add a beneficiary with percentage | `beneficiary` (principal), `percentage` (uint) |
| `deposit-funds` | Deposit STX into the will | `amount` (uint) |
| `withdraw-funds` | Withdraw STX from the will | `amount` (uint) |
| `verify-death` | Oracle verifies death certificate | `testator` (principal) |
| `execute-will` | Execute the will and distribute assets | `testator` (principal) |
| `emergency-execute` | Emergency execution by contact | `testator` (principal) |

### Read-Only Functions

| Function | Description | Returns |
|----------|-------------|---------|
| `get-will` | Get will details | Will data or none |
| `get-beneficiary` | Get beneficiary info | Beneficiary data or none |
| `get-death-certificate` | Get death certificate status | Certificate data or none |
| `get-oracle` | Get current oracle address | Oracle principal |
| `get-inactivity-threshold` | Get inactivity threshold blocks | Block count |

## 🔧 Configuration

### Inactivity Threshold
Default: 144,000 blocks (~100 days)
- Configurable by contract owner
- Triggers automatic execution after inactivity

### Oracle Integration
- Only the designated oracle can verify death certificates
- Oracle address must be set by contract owner
- Verification enables immediate will execution

## 🧪 Testing

Run the test suite:
```bash
clarinet test
```

### Sample Test Scenarios
- ✅ Will creation and fund deposit
- ✅ Beneficiary addition and percentage validation
- ✅ Oracle death certificate verification
- ✅ Inactivity-based execution
- ✅ Emergency contact execution
- ✅ Asset distribution accuracy

## 🔐 Security Features

- **Owner-only Oracle Setting** - Only contract deployer can set oracle
- **Execution Prevention** - Prevents double execution of wills
- **Fund Safety** - Secure STX transfer mechanisms
- **Permission Checks** - Validates caller permissions for all operations

## 🚨 Important Notes

- ⚠️ This is a demo contract for educational purposes
- ⚠️ Conduct thorough testing before mainnet deployment
- ⚠️ Consider legal implications in your jurisdiction
- ⚠️ Oracle security is critical for production use

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## 📄 License

This project is licensed under the MIT License - see the LICENSE file for details.

## 🆘 Support

For questions and support:
- 📧 Create an issue in this repository
- 💬 Join the Stacks Discord community
- 📚 Check the [Clarity documentation](https://docs.stacks.co/clarity/)

---

*Built with ❤️ using Clarity and Stacks blockchain*
