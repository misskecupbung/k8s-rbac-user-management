# Kubernetes RBAC and User Management

This guide covers Role-Based Access Control (RBAC) and creating users with X.509 certificates.

## RBAC Components

| Component | Scope | Description |
|-----------|-------|-------------|
| Role | Namespace | Permissions within a namespace |
| ClusterRole | Cluster | Cluster-wide permissions |
| RoleBinding | Namespace | Binds Role to users/groups |
| ClusterRoleBinding | Cluster | Binds ClusterRole to users/groups |

## Creating a New User with Certificates

### Step 1: Generate Private Key

```bash
mkdir certs
openssl genrsa -out certs/andy.key 2048
chmod 600 certs/andy.key
```

### Step 2: Create Certificate Signing Request

```bash
openssl req -new -key certs/andy.key -out certs/andy.csr \
  -subj "/CN=andy/O=developers"
```

- `CN` (Common Name) = username
- `O` (Organization) = group membership

### Step 3: Create Kubernetes CSR

```bash
cat > certs/andy-csr.yaml <<EOF
apiVersion: certificates.k8s.io/v1
kind: CertificateSigningRequest
metadata:
  name: andy-csr
spec:
  signerName: kubernetes.io/kube-apiserver-client
  request: $(cat certs/andy.csr | base64 | tr -d '\n')
  usages:
  - digital signature
  - key encipherment
  - client auth
EOF

kubectl create -f certs/andy-csr.yaml
```

### Step 4: Approve the CSR

```bash
kubectl get csr
kubectl certificate approve andy-csr
```

### Step 5: Extract the Certificate

```bash
kubectl get csr andy-csr -o jsonpath='{.status.certificate}' \
  | base64 --decode > certs/andy.crt
```

### Step 6: Configure kubectl Context

```bash
# Add user credentials
kubectl config set-credentials andy \
  --client-certificate=certs/andy.crt \
  --client-key=certs/andy.key \
  --embed-certs=true

# Create context
kubectl config set-context andy-context \
  --cluster=kubernetes \
  --user=andy \
  --namespace=default

# Use the context
kubectl config use-context andy-context
```

## Role Examples

### Developer Role (Namespace-scoped)

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: developer
  namespace: development
rules:
- apiGroups: ["", "apps", "batch"]
  resources: ["pods", "deployments", "jobs", "services", "configmaps"]
  verbs: ["get", "list", "watch", "create", "update", "delete"]
- apiGroups: [""]
  resources: ["pods/log", "pods/exec"]
  verbs: ["get", "create"]
```

### Read-Only ClusterRole

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: read-only
rules:
- apiGroups: ["*"]
  resources: ["*"]
  verbs: ["get", "list", "watch"]
```

## Binding Examples

### RoleBinding

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: developer-binding
  namespace: development
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: developer
subjects:
- kind: User
  name: andy
  apiGroup: rbac.authorization.k8s.io
- kind: Group
  name: developers
  apiGroup: rbac.authorization.k8s.io
```

### ClusterRoleBinding

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: read-only-binding
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: read-only
subjects:
- kind: Group
  name: viewers
  apiGroup: rbac.authorization.k8s.io
```

## Built-in ClusterRoles

| Role | Description |
|------|-------------|
| `cluster-admin` | Full access to everything |
| `admin` | Full access within a namespace |
| `edit` | Read/write access to most resources |
| `view` | Read-only access to most resources |

## Verify Permissions

```bash
# Check what you can do
kubectl auth can-i --list

# Check specific action
kubectl auth can-i create pods -n development

# Check as another user (admin only)
kubectl auth can-i create pods --as andy -n development
```

## Accessing the API Server Directly

```bash
# Get API endpoint
api_endpoint=$(kubectl get endpoints kubernetes | tail -1 | awk '{print "https://" $2}')

# Access with certificates
sudo curl -s \
  --cacert /etc/kubernetes/pki/ca.crt \
  --cert /etc/kubernetes/pki/apiserver-kubelet-client.crt \
  --key /etc/kubernetes/pki/apiserver-kubelet-client.key \
  $api_endpoint

# List available APIs
sudo curl -s \
  --cacert /etc/kubernetes/pki/ca.crt \
  --cert /etc/kubernetes/pki/apiserver-kubelet-client.crt \
  --key /etc/kubernetes/pki/apiserver-kubelet-client.key \
  $api_endpoint/apis
```

## Best Practices

1. **Principle of least privilege** - Only grant necessary permissions
2. **Use groups** - Easier to manage than individual users
3. **Audit regularly** - Review bindings periodically
4. **Use namespaces** - Isolate teams with namespace-scoped roles
5. **Avoid cluster-admin** - Rarely needed for regular users

## Troubleshooting

```bash
# List all role bindings
kubectl get rolebinding --all-namespaces
kubectl get clusterrolebinding

# Describe a role
kubectl describe clusterrole admin

# View clusterrolebinding details
kubectl get clusterrolebinding cluster-admin -o yaml
```

## References

- [Kubernetes RBAC Documentation](https://kubernetes.io/docs/reference/access-authn-authz/rbac/)
- [Certificate Signing Requests](https://kubernetes.io/docs/reference/access-authn-authz/certificate-signing-requests/)
