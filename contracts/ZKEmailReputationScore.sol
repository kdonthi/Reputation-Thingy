// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

contract ZKEmailReputationScore {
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

    // Struct for ZK Email proof submissions
    struct ZKEmailProof {
        bytes32 proofHash;          // Hash of the ZK proof for uniqueness
        bytes proofData;            // Serialized ZK proof data
        bytes publicSignals;        // Public signals from the proof
        string extractedData;       // Data extracted via regex (e.g., subject, content)
        address submitter;          // Who submitted this proof
        string emailFrom;           // Email sender (from ZK proof)
        string emailTo;             // Email recipient (from ZK proof)
        AppName app;                // App type (detected or specified)
        uint256 timestamp;          // Email timestamp from proof
        bool isVerified;            // Whether the ZK proof was verified
        uint256 blockNumber;        // Block number when submitted
        string blueprintId;         // ZK Email blueprint used
    }

    // Struct for reputation nodes (similar to your delegation system)
    struct ReputationNode {
        address account;
        address verifiedBy; // Who verified this account (if any)
        mapping(address => uint256) trustScores; // Map of trust scores from other accounts
        ReputationNodeType nodeType;
        uint256 totalProofs;
        uint256 verifiedProofs;
        uint256 reputationScore;
        bool isActive;
        mapping(string => uint256) appActivityCount; // Track activity per app
    }

    // Storage mappings
    mapping(address => ReputationNode) public reputationNodes;
    mapping(bytes32 => ZKEmailProof) public zkEmailProofs;
    mapping(address => bytes32[]) public userProofs;
    mapping(string => bool) public trustedBlueprints; // Trusted ZK Email blueprints
    
    // Arrays for iteration
    address[] public allUsers;
    bytes32[] public allProofs;

    // Events
    event ZKEmailProofSubmitted(
        bytes32 indexed proofHash,
        address indexed submitter,
        AppName app,
        uint256 timestamp,
        string blueprintId
    );
    
    event ZKEmailProofVerified(
        bytes32 indexed proofHash,
        address indexed verifier,
        bool isValid
    );
    
    event ReputationUpdated(
        address indexed user,
        uint256 newScore,
        uint256 timestamp
    );

    event BlueprintAdded(
        string blueprintId,
        address indexed addedBy
    );

    // Modifiers
    modifier onlyVerifier() {
        require(
            reputationNodes[msg.sender].nodeType == ReputationNodeType.Verifier,
            "Only verifiers can perform this action"
        );
        _;
    }

    modifier proofExists(bytes32 _proofHash) {
        require(
            zkEmailProofs[_proofHash].timestamp != 0,
            "ZK Email proof does not exist"
        );
        _;
    }

    modifier trustedBlueprint(string memory _blueprintId) {
        require(
            trustedBlueprints[_blueprintId],
            "Blueprint is not trusted"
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

        // Add some default trusted blueprints
        trustedBlueprints["Bisht13/SuccinctZKResidencyInvite@v3"] = true;
        // Add more trusted blueprints as needed
    }

    // Function to add trusted blueprint (only verifiers)
    function addTrustedBlueprint(string memory _blueprintId) external onlyVerifier {
        trustedBlueprints[_blueprintId] = true;
        emit BlueprintAdded(_blueprintId, msg.sender);
    }

    // Function to submit a ZK Email proof
    function submitZKEmailProof(
        bytes32 _proofHash,
        bytes memory _proofData,
        bytes memory _publicSignals,
        string memory _extractedData,
        string memory _emailFrom,
        string memory _emailTo,
        AppName _app,
        uint256 _emailTimestamp,
        string memory _blueprintId
    ) external trustedBlueprint(_blueprintId) returns (bytes32) {
        
        require(_proofHash != 0, "Invalid proof hash");
        require(_proofData.length > 0, "Proof data cannot be empty");
        require(_emailTimestamp > 0, "Invalid email timestamp");
        
        // Ensure proof doesn't already exist
        require(
            zkEmailProofs[_proofHash].timestamp == 0,
            "ZK Email proof already exists"
        );
        
        // Create ZK Email proof entry
        ZKEmailProof storage newProof = zkEmailProofs[_proofHash];
        newProof.proofHash = _proofHash;
        newProof.proofData = _proofData;
        newProof.publicSignals = _publicSignals;
        newProof.extractedData = _extractedData;
        newProof.submitter = msg.sender;
        newProof.emailFrom = _emailFrom;
        newProof.emailTo = _emailTo;
        newProof.app = _app;
        newProof.timestamp = _emailTimestamp;
        newProof.isVerified = false; // Will be verified by verifiers
        newProof.blockNumber = block.number;
        newProof.blueprintId = _blueprintId;
        
        // Add to user's proofs
        userProofs[msg.sender].push(_proofHash);
        allProofs.push(_proofHash);
        
        // Initialize or update reputation node
        if (reputationNodes[msg.sender].account == address(0)) {
            ReputationNode storage node = reputationNodes[msg.sender];
            node.account = msg.sender;
            node.nodeType = ReputationNodeType.Individual;
            node.reputationScore = 100; // Starting score
            node.isActive = true;
            
            allUsers.push(msg.sender);
        }
        
        reputationNodes[msg.sender].totalProofs++;
        
        // Track app-specific activity
        string memory appName = _getAppNameString(_app);
        reputationNodes[msg.sender].appActivityCount[appName]++;
        
        emit ZKEmailProofSubmitted(_proofHash, msg.sender, _app, _emailTimestamp, _blueprintId);
        
        return _proofHash;
    }

    // Function for verifiers to verify ZK Email proofs
    function verifyZKEmailProof(
        bytes32 _proofHash,
        bool _isValid
    ) external onlyVerifier proofExists(_proofHash) {
        require(!zkEmailProofs[_proofHash].isVerified, "Proof already verified");
        
        // Mark proof as verified
        zkEmailProofs[_proofHash].isVerified = _isValid;
        
        if (_isValid) {
            // Update reputation scores
            address proofOwner = zkEmailProofs[_proofHash].submitter;
            reputationNodes[proofOwner].verifiedProofs++;
            
            // Update reputation score based on verification
            _updateReputationScore(proofOwner);
        }
        
        emit ZKEmailProofVerified(_proofHash, msg.sender, _isValid);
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
        uint256 proofBonus = (node.verifiedProofs * 15); // 15 points per verified ZK proof (higher than regular messages)
        uint256 totalProofPenalty = node.totalProofs > node.verifiedProofs ? 
            (node.totalProofs - node.verifiedProofs) * 3 : 0; // -3 points per unverified proof
        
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
        
        // Bonus for app diversity (having proofs from multiple apps)
        uint256 diversityBonus = _calculateDiversityBonus(_user);
        
        // Calculate final score
        uint256 newScore = baseScore + proofBonus + trustBonus + diversityBonus;
        if (newScore > totalProofPenalty) {
            newScore -= totalProofPenalty;
        } else {
            newScore = 1; // Minimum score
        }
        
        node.reputationScore = newScore;
        
        emit ReputationUpdated(_user, newScore, block.timestamp);
    }

    // Calculate bonus for app diversity
    function _calculateDiversityBonus(address _user) internal view returns (uint256) {
        ReputationNode storage node = reputationNodes[_user];
        uint256 activeApps = 0;
        
        // Check how many different apps the user has activity on
        string[9] memory appNames = ["WhatsApp", "Telegram", "Discord", "Slack", "Email", "SMS", "Twitter", "Reddit", "Other"];
        
        for (uint256 i = 0; i < appNames.length; i++) {
            if (node.appActivityCount[appNames[i]] > 0) {
                activeApps++;
            }
        }
        
        // Bonus: 20 points for each additional app beyond the first
        return activeApps > 1 ? (activeApps - 1) * 20 : 0;
    }

    // Helper function to convert AppName enum to string
    function _getAppNameString(AppName _app) internal pure returns (string memory) {
        if (_app == AppName.WhatsApp) return "WhatsApp";
        if (_app == AppName.Telegram) return "Telegram";
        if (_app == AppName.Discord) return "Discord";
        if (_app == AppName.Slack) return "Slack";
        if (_app == AppName.Email) return "Email";
        if (_app == AppName.SMS) return "SMS";
        if (_app == AppName.Twitter) return "Twitter";
        if (_app == AppName.Reddit) return "Reddit";
        return "Other";
    }

    // Function to become a verifier (requires high reputation and community approval)
    function becomeVerifier() external {
        require(reputationNodes[msg.sender].reputationScore >= 750, "Insufficient reputation to become verifier");
        require(reputationNodes[msg.sender].nodeType == ReputationNodeType.Individual, "Already a verifier");
        require(reputationNodes[msg.sender].verifiedProofs >= 10, "Need at least 10 verified proofs");
        
        reputationNodes[msg.sender].nodeType = ReputationNodeType.Verifier;
        reputationNodes[msg.sender].reputationScore += 300; // Bonus for becoming verifier
    }

    // View functions
    function getUserProofs(address _user) external view returns (bytes32[] memory) {
        return userProofs[_user];
    }

    function getZKEmailProofDetails(bytes32 _proofHash) external view returns (
        bytes memory proofData,
        bytes memory publicSignals,
        string memory extractedData,
        address submitter,
        string memory emailFrom,
        string memory emailTo,
        AppName app,
        uint256 timestamp,
        bool isVerified,
        string memory blueprintId
    ) {
        ZKEmailProof storage proof = zkEmailProofs[_proofHash];
        return (
            proof.proofData,
            proof.publicSignals,
            proof.extractedData,
            proof.submitter,
            proof.emailFrom,
            proof.emailTo,
            proof.app,
            proof.timestamp,
            proof.isVerified,
            proof.blueprintId
        );
    }

    function getReputationScore(address _user) external view returns (uint256) {
        return reputationNodes[_user].reputationScore;
    }

    function getTrustScore(address _trustee, address _trustor) external view returns (uint256) {
        return reputationNodes[_trustee].trustScores[_trustor];
    }

    function getAppActivityCount(address _user, string memory _appName) external view returns (uint256) {
        return reputationNodes[_user].appActivityCount[_appName];
    }

    function getAllUsers() external view returns (address[] memory) {
        return allUsers;
    }

    function getAllProofs() external view returns (bytes32[] memory) {
        return allProofs;
    }

    function getStats(address _user) external view returns (
        uint256 totalProofs,
        uint256 verifiedProofs,
        uint256 reputationScore,
        ReputationNodeType nodeType,
        bool isActive
    ) {
        ReputationNode storage node = reputationNodes[_user];
        return (
            node.totalProofs,
            node.verifiedProofs,
            node.reputationScore,
            node.nodeType,
            node.isActive
        );
    }

    function isBlueprintTrusted(string memory _blueprintId) external view returns (bool) {
        return trustedBlueprints[_blueprintId];
    }
}