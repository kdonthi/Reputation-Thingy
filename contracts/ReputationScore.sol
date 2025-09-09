// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

contract ReputationScore {
    // Enum for different app types
    enum AppName {
        WhatsApp,
        Telegram,
        Discord,
        Slack,
        Email,
        SMS,
        Twitter,
        Reddit,
        Other
    }

    // Enum for reputation node types
    enum ReputationNodeType {
        Individual,
        Verifier
    }

    // Struct for message submissions
    struct Message {
        uint256 timestamp;
        bytes data;
        address source;
        AppName app;
        bool verified;
        uint256 blockNumber;
        bytes32 messageHash;
    }

    // Struct for reputation nodes (similar to your delegation system)
    struct ReputationNode {
        address account;
        address verifiedBy; // Who verified this account (if any)
        mapping(address => uint256) trustScores; // Map of trust scores from other accounts
        ReputationNodeType nodeType;
        uint256 totalMessages;
        uint256 verifiedMessages;
        uint256 reputationScore;
        bool isActive;
    }

    // Struct for proof of regex verification
    struct RegexProof {
        string pattern;
        bytes proof;
        bool isValid;
        address verifier;
        uint256 timestamp;
    }

    // Storage mappings
    mapping(address => ReputationNode) public reputationNodes;
    mapping(bytes32 => Message) public messages;
    mapping(address => bytes32[]) public userMessages;
    mapping(bytes32 => RegexProof) public regexProofs;
    
    // Arrays for iteration
    address[] public allUsers;
    bytes32[] public allMessages;

    // Events
    event MessageSubmitted(
        bytes32 indexed messageHash,
        address indexed sender,
        AppName app,
        uint256 timestamp
    );
    
    event MessageVerified(
        bytes32 indexed messageHash,
        address indexed verifier,
        bool isValid
    );
    
    event ReputationUpdated(
        address indexed user,
        uint256 newScore,
        uint256 timestamp
    );
    
    event RegexProofSubmitted(
        bytes32 indexed messageHash,
        address indexed verifier,
        string pattern
    );

    // Modifiers
    modifier onlyVerifier() {
        require(
            reputationNodes[msg.sender].nodeType == ReputationNodeType.Verifier,
            "Only verifiers can perform this action"
        );
        _;
    }

    modifier messageExists(bytes32 _messageHash) {
        require(
            messages[_messageHash].timestamp != 0,
            "Message does not exist"
        );
        _;
    }

    constructor() {
        // Initialize the contract deployer as the first verifier
        ReputationNode storage node = reputationNodes[msg.sender];
        node.account = msg.sender;
        node.nodeType = ReputationNodeType.Verifier;
        node.reputationScore = 1000; // Starting score for verifiers
        node.isActive = true;
        
        allUsers.push(msg.sender);
    }

    // Function to submit a message
    function submitMessage(
        bytes memory _data,
        AppName _app
    ) external returns (bytes32) {
        require(_data.length > 0, "Message data cannot be empty");
        
        // Create message hash
        bytes32 messageHash = keccak256(
            abi.encodePacked(
                block.timestamp,
                _data,
                msg.sender,
                _app,
                block.number
            )
        );
        
        // Ensure message doesn't already exist
        require(
            messages[messageHash].timestamp == 0,
            "Message already exists"
        );
        
        // Create message
        Message storage newMessage = messages[messageHash];
        newMessage.timestamp = block.timestamp;
        newMessage.data = _data;
        newMessage.source = msg.sender;
        newMessage.app = _app;
        newMessage.verified = false;
        newMessage.blockNumber = block.number;
        newMessage.messageHash = messageHash;
        
        // Add to user's messages
        userMessages[msg.sender].push(messageHash);
        allMessages.push(messageHash);
        
        // Initialize or update reputation node
        if (reputationNodes[msg.sender].account == address(0)) {
            ReputationNode storage node = reputationNodes[msg.sender];
            node.account = msg.sender;
            node.nodeType = ReputationNodeType.Individual;
            node.reputationScore = 100; // Starting score
            node.isActive = true;
            
            allUsers.push(msg.sender);
        }
        
        reputationNodes[msg.sender].totalMessages++;
        
        emit MessageSubmitted(messageHash, msg.sender, _app, block.timestamp);
        
        return messageHash;
    }

    // Function to verify a message with regex proof
    function verifyMessageWithRegex(
        bytes32 _messageHash,
        string memory _pattern,
        bytes memory _proof
    ) external onlyVerifier messageExists(_messageHash) {
        require(!messages[_messageHash].verified, "Message already verified");
        
        // Store regex proof
        RegexProof storage proof = regexProofs[_messageHash];
        proof.pattern = _pattern;
        proof.proof = _proof;
        proof.isValid = true; // In a real implementation, this would validate the proof
        proof.verifier = msg.sender;
        proof.timestamp = block.timestamp;
        
        // Mark message as verified
        messages[_messageHash].verified = true;
        
        // Update reputation scores
        address messageOwner = messages[_messageHash].source;
        reputationNodes[messageOwner].verifiedMessages++;
        
        // Update reputation score based on verification
        _updateReputationScore(messageOwner);
        
        emit MessageVerified(_messageHash, msg.sender, true);
        emit RegexProofSubmitted(_messageHash, msg.sender, _pattern);
    }

    // Function to add trust score between users
    function addTrustScore(address _targetUser, uint256 _score) external {
        require(_targetUser != msg.sender, "Cannot trust yourself");
        require(_score <= 100, "Trust score cannot exceed 100");
        require(reputationNodes[msg.sender].isActive, "Your account is not active");
        require(reputationNodes[_targetUser].isActive, "Target account is not active");
        
        reputationNodes[_targetUser].trustScores[msg.sender] = _score;
        
        // Recalculate reputation score
        _updateReputationScore(_targetUser);
    }

    // Internal function to update reputation score
    function _updateReputationScore(address _user) internal {
        ReputationNode storage node = reputationNodes[_user];
        
        if (!node.isActive) return;
        
        uint256 baseScore = 100;
        uint256 messageBonus = (node.verifiedMessages * 10); // 10 points per verified message
        uint256 totalMessagePenalty = node.totalMessages > node.verifiedMessages ? 
            (node.totalMessages - node.verifiedMessages) * 2 : 0; // -2 points per unverified message
        
        // Calculate average trust score
        uint256 trustSum = 0;
        uint256 trustCount = 0;
        
        for (uint256 i = 0; i < allUsers.length; i++) {
            address trustor = allUsers[i];
            if (trustor != _user && node.trustScores[trustor] > 0) {
                trustSum += node.trustScores[trustor];
                trustCount++;
            }
        }
        
        uint256 trustBonus = trustCount > 0 ? (trustSum / trustCount) * 5 : 0; // 5x multiplier for trust
        
        // Calculate final score
        uint256 newScore = baseScore + messageBonus + trustBonus;
        if (newScore > totalMessagePenalty) {
            newScore -= totalMessagePenalty;
        } else {
            newScore = 1; // Minimum score
        }
        
        node.reputationScore = newScore;
        
        emit ReputationUpdated(_user, newScore, block.timestamp);
    }

    // Function to become a verifier (simplified - in reality would need governance)
    function becomeVerifier() external {
        require(reputationNodes[msg.sender].reputationScore >= 500, "Insufficient reputation to become verifier");
        require(reputationNodes[msg.sender].nodeType == ReputationNodeType.Individual, "Already a verifier");
        
        reputationNodes[msg.sender].nodeType = ReputationNodeType.Verifier;
        reputationNodes[msg.sender].reputationScore += 200; // Bonus for becoming verifier
    }

    // View functions
    function getUserMessages(address _user) external view returns (bytes32[] memory) {
        return userMessages[_user];
    }

    function getMessageDetails(bytes32 _messageHash) external view returns (
        uint256 timestamp,
        bytes memory data,
        address source,
        AppName app,
        bool verified,
        uint256 blockNumber
    ) {
        Message storage message = messages[_messageHash];
        return (
            message.timestamp,
            message.data,
            message.source,
            message.app,
            message.verified,
            message.blockNumber
        );
    }

    function getReputationScore(address _user) external view returns (uint256) {
        return reputationNodes[_user].reputationScore;
    }

    function getTrustScore(address _trustee, address _trustor) external view returns (uint256) {
        return reputationNodes[_trustee].trustScores[_trustor];
    }

    function getRegexProof(bytes32 _messageHash) external view returns (
        string memory pattern,
        bytes memory proof,
        bool isValid,
        address verifier,
        uint256 timestamp
    ) {
        RegexProof storage regexProof = regexProofs[_messageHash];
        return (
            regexProof.pattern,
            regexProof.proof,
            regexProof.isValid,
            regexProof.verifier,
            regexProof.timestamp
        );
    }

    function getAllUsers() external view returns (address[] memory) {
        return allUsers;
    }

    function getAllMessages() external view returns (bytes32[] memory) {
        return allMessages;
    }

    function getStats(address _user) external view returns (
        uint256 totalMessages,
        uint256 verifiedMessages,
        uint256 reputationScore,
        ReputationNodeType nodeType,
        bool isActive
    ) {
        ReputationNode storage node = reputationNodes[_user];
        return (
            node.totalMessages,
            node.verifiedMessages,
            node.reputationScore,
            node.nodeType,
            node.isActive
        );
    }
}