// ZK Email Service for Reputation System
// This service generates proofs from emails and prepares data for smart contract submission

import zkeSDK, { Proof } from "@zk-email/sdk";
import fs from "fs/promises";
import { createHash } from "crypto";

class ZKEmailReputationService {
    constructor() {
        this.sdk = zkeSDK();
        this.blueprintCache = new Map();
    }

    /**
     * Generate a ZK proof from an email file
     * @param {string} emailPath - Path to the .eml email file
     * @param {string} blueprintId - Blueprint ID for the specific email type
     * @returns {Object} Proof data formatted for smart contract
     */
    async generateProofFromEmail(emailPath, blueprintId = "default") {
        try {
            console.log(`Generating proof for email: ${emailPath}`);
            
            // Read email file
            const eml = await fs.readFile(emailPath, "utf-8");
            
            // Get or cache blueprint
            let blueprint;
            if (this.blueprintCache.has(blueprintId)) {
                blueprint = this.blueprintCache.get(blueprintId);
            } else {
                // Use a default blueprint or specify your own
                blueprint = await this.sdk.getBlueprint("Bisht13/SuccinctZKResidencyInvite@v3");
                this.blueprintCache.set(blueprintId, blueprint);
            }
            
            const prover = blueprint.createProver();
            
            // Generate proof
            const proof = await prover.generateProof(eml);
            
            // Verify proof off-chain first
            const verification = await blueprint.verifyProof(proof);
            
            if (!verification.isValid) {
                throw new Error("Generated proof is invalid");
            }
            
            // Extract metadata from email
            const emailMetadata = this.extractEmailMetadata(eml);
            
            // Format for smart contract
            const formattedProof = this.formatProofForContract(proof, emailMetadata);
            
            console.log("Proof generated successfully");
            return formattedProof;
            
        } catch (error) {
            console.error("Error generating proof:", error);
            throw error;
        }
    }

    /**
     * Extract relevant metadata from email content
     * @param {string} eml - Raw email content
     * @returns {Object} Extracted metadata
     */
    extractEmailMetadata(eml) {
        const lines = eml.split('\n');
        const metadata = {
            timestamp: null,
            from: null,
            to: null,
            subject: null,
            messageId: null,
            appSource: 'Email' // Default to email, can be enhanced
        };

        for (const line of lines) {
            const lowerLine = line.toLowerCase();
            
            if (lowerLine.startsWith('date:')) {
                metadata.timestamp = new Date(line.substring(5).trim()).getTime();
            } else if (lowerLine.startsWith('from:')) {
                metadata.from = line.substring(5).trim();
            } else if (lowerLine.startsWith('to:')) {
                metadata.to = line.substring(3).trim();
            } else if (lowerLine.startsWith('subject:')) {
                metadata.subject = line.substring(8).trim();
            } else if (lowerLine.startsWith('message-id:')) {
                metadata.messageId = line.substring(11).trim();
            }
            
            // Detect app source from common patterns
            if (lowerLine.includes('whatsapp')) {
                metadata.appSource = 'WhatsApp';
            } else if (lowerLine.includes('telegram')) {
                metadata.appSource = 'Telegram';
            } else if (lowerLine.includes('discord')) {
                metadata.appSource = 'Discord';
            } else if (lowerLine.includes('slack')) {
                metadata.appSource = 'Slack';
            }
        }

        return metadata;
    }

    /**
     * Format proof data for smart contract consumption
     * @param {Proof} proof - ZK Email proof object
     * @param {Object} metadata - Extracted email metadata
     * @returns {Object} Formatted data for contract
     */
    formatProofForContract(proof, metadata) {
        // Create a hash of the proof for unique identification
        const proofHash = createHash('sha256')
            .update(JSON.stringify(proof))
            .digest('hex');

        // Map app source to enum value (should match contract enum)
        const appEnumMap = {
            'WhatsApp': 0,
            'Telegram': 1,
            'Discord': 2,
            'Slack': 3,
            'Email': 4,
            'SMS': 5,
            'Twitter': 6,
            'Reddit': 7,
            'Other': 8
        };

        return {
            proofHash: `0x${proofHash}`,
            proofData: JSON.stringify(proof),
            publicSignals: proof.publicSignals || [],
            timestamp: metadata.timestamp || Date.now(),
            extractedData: metadata.subject || '',
            emailFrom: metadata.from || '',
            emailTo: metadata.to || '',
            messageId: metadata.messageId || '',
            appSource: appEnumMap[metadata.appSource] || 8, // Default to 'Other'
            isValid: true
        };
    }

    /**
     * Verify a proof on-chain (requires blockchain connection)
     * @param {Proof} proof - ZK Email proof object
     * @param {string} blueprintId - Blueprint ID used to generate the proof
     * @returns {boolean} Verification result
     */
    async verifyProofOnChain(proof, blueprintId = "default") {
        try {
            const blueprint = this.blueprintCache.get(blueprintId) || 
                await this.sdk.getBlueprint("Bisht13/SuccinctZKResidencyInvite@v3");
            
            const verification = await blueprint.verifyProofOnChain(proof);
            return verification.isValid;
        } catch (error) {
            console.error("Error verifying proof on-chain:", error);
            return false;
        }
    }

    /**
     * Process multiple emails in batch
     * @param {string[]} emailPaths - Array of email file paths
     * @param {string} blueprintId - Blueprint ID to use
     * @returns {Array} Array of formatted proofs
     */
    async batchProcessEmails(emailPaths, blueprintId = "default") {
        const results = [];
        
        for (const emailPath of emailPaths) {
            try {
                const proof = await this.generateProofFromEmail(emailPath, blueprintId);
                results.push({
                    success: true,
                    emailPath,
                    proof
                });
            } catch (error) {
                results.push({
                    success: false,
                    emailPath,
                    error: error.message
                });
            }
        }
        
        return results;
    }
}

// Example usage
async function main() {
    const service = new ZKEmailReputationService();
    
    try {
        // Example: Process a single email
        const proof = await service.generateProofFromEmail("./sample-email.eml");
        console.log("Generated proof:", proof);
        
        // The proof can now be submitted to your smart contract
        // You would use web3/ethers.js to call your contract's submitZKProof function
        
    } catch (error) {
        console.error("Error in main:", error);
    }
}

// Export for use as a module
export default ZKEmailReputationService;

// Run if called directly
if (import.meta.url === `file://${process.argv[1]}`) {
    main();
}