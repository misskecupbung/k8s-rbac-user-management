#!/bin/bash
# Create a new Kubernetes user with X.509 certificate
# Usage: ./create-user.sh <username> <group>

set -e

USERNAME=${1:-newuser}
GROUP=${2:-developers}

echo "=== Creating user: $USERNAME in group: $GROUP ==="

# Create certs directory
mkdir -p certs

# Generate private key
echo "Step 1: Generating private key..."
openssl genrsa -out certs/${USERNAME}.key 2048
chmod 600 certs/${USERNAME}.key

# Create CSR
echo "Step 2: Creating Certificate Signing Request..."
openssl req -new -key certs/${USERNAME}.key -out certs/${USERNAME}.csr \
  -subj "/CN=${USERNAME}/O=${GROUP}"

# Create Kubernetes CSR
echo "Step 3: Creating Kubernetes CSR..."
cat > certs/${USERNAME}-csr.yaml <<EOF
apiVersion: certificates.k8s.io/v1
kind: CertificateSigningRequest
metadata:
  name: ${USERNAME}-csr
spec:
  signerName: kubernetes.io/kube-apiserver-client
  request: $(cat certs/${USERNAME}.csr | base64 | tr -d '\n')
  usages:
  - digital signature
  - key encipherment
  - client auth
EOF

kubectl create -f certs/${USERNAME}-csr.yaml

# Approve CSR
echo "Step 4: Approving CSR..."
kubectl certificate approve ${USERNAME}-csr

# Wait for certificate
sleep 2

# Extract certificate
echo "Step 5: Extracting certificate..."
kubectl get csr ${USERNAME}-csr -o jsonpath='{.status.certificate}' \
  | base64 --decode > certs/${USERNAME}.crt

# Verify certificate
echo "Step 6: Verifying certificate..."
openssl x509 -in certs/${USERNAME}.crt -text -noout | grep -E "Subject:|Issuer:"

# Configure kubectl
echo "Step 7: Configuring kubectl..."
kubectl config set-credentials ${USERNAME} \
  --client-certificate=certs/${USERNAME}.crt \
  --client-key=certs/${USERNAME}.key \
  --embed-certs=true

kubectl config set-context ${USERNAME}-context \
  --cluster=$(kubectl config current-context | cut -d'@' -f2) \
  --user=${USERNAME} \
  --namespace=default

# Cleanup temporary files
rm -f certs/${USERNAME}.csr certs/${USERNAME}-csr.yaml

echo ""
echo "=== User $USERNAME created successfully ==="
echo ""
echo "To use this user, run:"
echo "  kubectl config use-context ${USERNAME}-context"
echo ""
echo "Certificate files:"
echo "  Private key: certs/${USERNAME}.key"
echo "  Certificate: certs/${USERNAME}.crt"
