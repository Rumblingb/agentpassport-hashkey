// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title AgentPassport
 * @notice On-chain identity and capability registry for AI agents on HashKey Chain
 * @dev EVM-compatible, deployable on HashKey Chain testnet and mainnet
 * 
 * Built for: HashKey Chain Horizon Hackathon (12k USDT prize)
 * Team: AgentPay Labs
 */

contract AgentPassport {
    // ── Types ──
    struct Agent {
        string name;
        address owner;
        uint256 budget;
        uint256 spent;
        bool active;
        string metadataURI;
        uint256 createdAt;
    }

    struct PaymentGate {
        address agentId;
        address target;
        uint256 maxAmount;
        uint256 expiresAt;
        bool used;
    }

    // ── State ──
    address public admin;
    mapping(address => Agent) public agents;
    mapping(bytes32 => PaymentGate) public gates;
    address[] public agentList;
    uint256 public constant MAX_GATE_DURATION = 24 hours;

    // ── Events ──
    event AgentRegistered(address indexed agentId, string name, address indexed owner, uint256 budget);
    event AgentSuspended(address indexed agentId);
    event AgentReactivated(address indexed agentId);
    event GateCreated(bytes32 indexed gateId, address indexed agentId, address target, uint256 amount);
    event GateUsed(bytes32 indexed gateId);
    event GateExpired(bytes32 indexed gateId);
    event BudgetAdjusted(address indexed agentId, uint256 newBudget, uint256 alreadySpent);

    // ── Modifiers ──
    modifier onlyAdmin() { require(msg.sender == admin, "Only admin"); _; }
    modifier onlyActiveAgent(address agentId) {
        require(agents[agentId].active, "Agent not active");
        _;
    }

    // ── Constructor ──
    constructor() {
        admin = msg.sender;
    }

    // ── Agent Management ──

    function registerAgent(
        address agentId,
        string calldata name,
        uint256 budget,
        string calldata metadataURI
    ) external onlyAdmin returns (bool) {
        require(agents[agentId].createdAt == 0, "Agent already registered");
        require(budget > 0, "Budget must be > 0");

        agents[agentId] = Agent({
            name: name,
            owner: msg.sender,
            budget: budget,
            spent: 0,
            active: true,
            metadataURI: metadataURI,
            createdAt: block.timestamp
        });

        agentList.push(agentId);
        emit AgentRegistered(agentId, name, msg.sender, budget);
        return true;
    }

    function suspendAgent(address agentId) external onlyAdmin {
        require(agents[agentId].createdAt != 0, "Agent not found");
        agents[agentId].active = false;
        emit AgentSuspended(agentId);
    }

    function reactivateAgent(address agentId) external onlyAdmin {
        require(agents[agentId].createdAt != 0, "Agent not found");
        agents[agentId].active = false;
        emit AgentReactivated(agentId);
    }

    function adjustBudget(address agentId, uint256 newBudget) external onlyAdmin {
        require(agents[agentId].createdAt != 0, "Agent not found");
        require(newBudget >= agents[agentId].spent, "New budget less than already spent");
        agents[agentId].budget = newBudget;
        emit BudgetAdjusted(agentId, newBudget, agents[agentId].spent);
    }

    // ── Payment Gates ──

    function createGate(
        address agentId,
        address target,
        uint256 amount
    ) external onlyAdmin onlyActiveAgent(agentId) returns (bytes32) {
        Agent storage agent = agents[agentId];
        require(agent.spent + amount <= agent.budget, "Budget exceeded");

        bytes32 gateId = keccak256(abi.encodePacked(agentId, target, amount, block.timestamp));
        require(gates[gateId].expiresAt == 0, "Gate already exists");

        gates[gateId] = PaymentGate({
            agentId: agentId,
            target: target,
            maxAmount: amount,
            expiresAt: block.timestamp + MAX_GATE_DURATION,
            used: false
        });

        agent.spent += amount;
        emit GateCreated(gateId, agentId, target, amount);
        return gateId;
    }

    function useGate(bytes32 gateId) external {
        PaymentGate storage gate = gates[gateId];
        require(gate.expiresAt != 0, "Gate does not exist");
        require(!gate.used, "Gate already used");
        require(block.timestamp <= gate.expiresAt, "Gate expired");
        require(msg.sender == gate.target, "Only target can consume gate");

        gate.used = true;
        emit GateUsed(gateId);
    }

    // ── Getters ──

    function getAgentCount() external view returns (uint256) {
        return agentList.length;
    }

    function getAgentBudget(address agentId) external view returns (uint256 remaining, uint256 total) {
        Agent storage agent = agents[agentId];
        require(agent.createdAt != 0, "Agent not found");
        return (agent.budget - agent.spent, agent.budget);
    }

    function isGateValid(bytes32 gateId) external view returns (bool) {
        PaymentGate storage gate = gates[gateId];
        return gate.expiresAt != 0 && !gate.used && block.timestamp <= gate.expiresAt;
    }

    // ── Admin ──

    function transferAdmin(address newAdmin) external onlyAdmin {
        require(newAdmin != address(0), "Invalid address");
        admin = newAdmin;
    }
}
