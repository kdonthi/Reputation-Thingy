import { useState } from 'react'
import zkeSDK, { Proof } from "@zk-email/sdk"

interface ZKEmailProofData {
  proofHash: string;
  proofData: string;
  publicSignals: any[];
  timestamp: number;
  extractedData: string;
  emailFrom: string;
  emailTo: string;
  messageId: string;
  appSource: number;
  isValid: boolean;
}

export default function ZKEmailReputationUploader() {
  const [proof, setProof] = useState<Proof | null>(null);
  const [proofData, setProofData] = useState<ZKEmailProofData | null>(null);
  const [loading, setLoading] = useState(false);
  const [verification, setVerification] = useState<any>(null);
  const [selectedApp, setSelectedApp] = useState<number>(4); // Default to Email
  const [blueprintId, setBlueprintId] = useState("Bisht13/SuccinctZKResidencyInvite@v3");

  // App enum mapping (should match your smart contract)
  const appNames = [
    'WhatsApp', 'Telegram', 'Discord', 'Slack', 
    'Email', 'SMS', 'Twitter', 'Reddit', 'Other'
  ];

  const extractEmailMetadata = (eml: string) => {
    const lines = eml.split('\n');
    const metadata = {
      timestamp: null as number | null,
      from: '',
      to: '',
      subject: '',
      messageId: '',
      appSource: 4 // Default to Email
    };

    for (const line of lines) {
      const lowerLine = line.toLowerCase();
      
      if (lowerLine.startsWith('date:')) {
        const dateStr = line.substring(5).trim();
        metadata.timestamp = new Date(dateStr).getTime();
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
        metadata.appSource = 0; // WhatsApp
      } else if (lowerLine.includes('telegram')) {
        metadata.appSource = 1; // Telegram
      } else if (lowerLine.includes('discord')) {
        metadata.appSource = 2; // Discord
      } else if (lowerLine.includes('slack')) {
        metadata.appSource = 3; // Slack
      } else if (lowerLine.includes('twitter')) {
        metadata.appSource = 6; // Twitter
      } else if (lowerLine.includes('reddit')) {
        metadata.appSource = 7; // Reddit
      }
    }

    return metadata;
  };

  const formatProofForContract = (proof: Proof, metadata: any): ZKEmailProofData => {
    // Create a hash of the proof for unique identification
    const proofString = JSON.stringify(proof);
    const encoder = new TextEncoder();
    const data = encoder.encode(proofString);
    
    // Simple hash (in production, use a proper hash function)
    let hash = 0;
    for (let i = 0; i < data.length; i++) {
      hash = ((hash << 5) - hash + data[i]) & 0xffffffff;
    }
    const proofHash = `0x${Math.abs(hash).toString(16).padStart(64, '0')}`;

    return {
      proofHash,
      proofData: JSON.stringify(proof),
      publicSignals: proof.publicSignals || [],
      timestamp: metadata.timestamp || Date.now(),
      extractedData: metadata.subject || '',
      emailFrom: metadata.from || '',
      emailTo: metadata.to || '',
      messageId: metadata.messageId || '',
      appSource: selectedApp, // Use selected app or detected
      isValid: true
    };
  };

  const handleFileUpload = async (event: React.ChangeEvent<HTMLInputElement>) => {
    const file = event.target.files?.[0];
    if (!file) return;

    setLoading(true);
    setProof(null);
    setProofData(null);
    setVerification(null);

    try {
      // Read the file as text
      const eml = await file.text();

      // Extract metadata from email
      const metadata = extractEmailMetadata(eml);

      // Initialize the SDK
      const sdk = zkeSDK();

      // Get the blueprint
      const blueprint = await sdk.getBlueprint(blueprintId);

      // Create a prover
      const prover = blueprint.createProver();
      
      // Generate the proof
      const generatedProof = await prover.generateProof(eml);
      setProof(generatedProof);

      // Format proof data for smart contract
      const formattedProof = formatProofForContract(generatedProof, metadata);
      setProofData(formattedProof);

      // Verify the proof off chain first
      const offChainVerification = await blueprint.verifyProof(generatedProof);
      
      // Try on-chain verification (might fail in some environments)
      let onChainVerification = null;
      try {
        onChainVerification = await blueprint.verifyProofOnChain(generatedProof);
      } catch (error) {
        console.warn("On-chain verification failed (this is normal in some environments):", error);
      }

      setVerification({
        offChain: offChainVerification,
        onChain: onChainVerification
      });

      console.log("Verification:", { offChain: offChainVerification, onChain: onChainVerification });
      console.log("Formatted proof data:", formattedProof);

    } catch (error) {
      console.error("Error generating proof:", error);
      alert(`Error generating proof: ${error instanceof Error ? error.message : 'Unknown error'}`);
    } finally {
      setLoading(false);
    }
  };

  const submitToContract = async () => {
    if (!proofData) {
      alert("No proof data available to submit");
      return;
    }

    // Here you would use your web3/ethers.js setup to call your smart contract
    console.log("Submitting to contract:", proofData);
    
    // Example of how you'd call your contract (pseudo-code):
    /*
    const contract = new ethers.Contract(CONTRACT_ADDRESS, CONTRACT_ABI, signer);
    const tx = await contract.submitZKEmailProof(
      proofData.proofHash,
      proofData.proofData,
      proofData.publicSignals,
      proofData.extractedData,
      proofData.emailFrom,
      proofData.emailTo,
      proofData.appSource,
      proofData.timestamp,
      blueprintId
    );
    await tx.wait();
    */
    
    alert("Ready to submit to contract! Check console for details.");
  };

  const copyProofData = () => {
    if (proofData) {
      navigator.clipboard.writeText(JSON.stringify(proofData, null, 2));
      alert("Proof data copied to clipboard!");
    }
  };

  return (
    <main className="container mx-auto p-6 max-w-4xl">
      <div className="bg-white shadow-lg rounded-lg p-6">
        <h1 className="text-3xl font-bold mb-6 text-gray-800">
          ZK Email Reputation Proof Generator
        </h1>
        
        <div className="mb-4">
          <label className="block text-sm font-medium text-gray-700 mb-2">
            Blueprint ID:
          </label>
          <input
            type="text"
            value={blueprintId}
            onChange={(e) => setBlueprintId(e.target.value)}
            className="w-full px-3 py-2 border border-gray-300 rounded-md focus:outline-none focus:ring-2 focus:ring-blue-500"
            placeholder="Enter ZK Email blueprint ID"
            disabled={loading}
          />
        </div>

        <div className="mb-4">
          <label className="block text-sm font-medium text-gray-700 mb-2">
            App Source:
          </label>
          <select
            value={selectedApp}
            onChange={(e) => setSelectedApp(parseInt(e.target.value))}
            className="w-full px-3 py-2 border border-gray-300 rounded-md focus:outline-none focus:ring-2 focus:ring-blue-500"
            disabled={loading}
          >
            {appNames.map((name, index) => (
              <option key={index} value={index}>
                {name}
              </option>
            ))}
          </select>
        </div>
        
        <div className="mb-6">
          <label className="block text-sm font-medium text-gray-700 mb-2">
            Upload Email File (.eml):
          </label>
          <input 
            type="file" 
            accept=".eml"
            onChange={handleFileUpload}
            disabled={loading}
            className="w-full px-3 py-2 border border-gray-300 rounded-md focus:outline-none focus:ring-2 focus:ring-blue-500 file:mr-4 file:py-2 file:px-4 file:rounded-md file:border-0 file:text-sm file:font-semibold file:bg-blue-50 file:text-blue-700 hover:file:bg-blue-100"
          />
        </div>
        
        {loading && (
          <div className="text-center py-4">
            <div className="inline-block animate-spin rounded-full h-8 w-8 border-b-2 border-blue-500"></div>
            <p className="mt-2 text-blue-600">Generating ZK proof...</p>
          </div>
        )}
        
        {verification && (
          <div className="mb-6 p-4 bg-green-50 border border-green-200 rounded-md">
            <h3 className="text-lg font-semibold text-green-800 mb-2">Verification Results:</h3>
            <p className="text-sm text-green-700">
              Off-chain: {verification.offChain?.isValid ? '✅ Valid' : '❌ Invalid'}
            </p>
            {verification.onChain && (
              <p className="text-sm text-green-700">
                On-chain: {verification.onChain?.isValid ? '✅ Valid' : '❌ Invalid'}
              </p>
            )}
          </div>
        )}

        {proofData && (
          <div className="mb-6">
            <h3 className="text-lg font-semibold text-gray-800 mb-3">Contract-Ready Proof Data:</h3>
            <div className="bg-gray-50 p-4 rounded-md border">
              <div className="grid grid-cols-1 md:grid-cols-2 gap-4 text-sm">
                <div>
                  <strong>Proof Hash:</strong> {proofData.proofHash.substring(0, 20)}...
                </div>
                <div>
                  <strong>App:</strong> {appNames[proofData.appSource]}
                </div>
                <div>
                  <strong>From:</strong> {proofData.emailFrom.substring(0, 30)}...
                </div>
                <div>
                  <strong>To:</strong> {proofData.emailTo.substring(0, 30)}...
                </div>
                <div>
                  <strong>Timestamp:</strong> {new Date(proofData.timestamp).toLocaleString()}
                </div>
                <div>
                  <strong>Extracted Data:</strong> {proofData.extractedData.substring(0, 30)}...
                </div>
              </div>
              
              <div className="mt-4 flex gap-2">
                <button
                  onClick={copyProofData}
                  className="px-4 py-2 bg-blue-500 text-white rounded-md hover:bg-blue-600 focus:outline-none focus:ring-2 focus:ring-blue-500"
                >
                  Copy Proof Data
                </button>
                <button
                  onClick={submitToContract}
                  className="px-4 py-2 bg-green-500 text-white rounded-md hover:bg-green-600 focus:outline-none focus:ring-2 focus:ring-green-500"
                >
                  Submit to Contract
                </button>
              </div>
            </div>
          </div>
        )}
        
        {proof && (
          <div>
            <h3 className="text-lg font-semibold text-gray-800 mb-3">Raw ZK Proof:</h3>
            <div className="bg-gray-100 p-4 rounded-md max-h-96 overflow-auto">
              <pre className="text-xs text-gray-700 whitespace-pre-wrap">
                {JSON.stringify(proof, null, 2)}
              </pre>
            </div>
          </div>
        )}
      </div>
    </main>
  )
}